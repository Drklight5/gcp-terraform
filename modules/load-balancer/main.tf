locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  name = "banorte-${var.environment}-${var.domain}-lb"

  external = var.enable_external
  internal = var.enable_internal

  # Se genera un certificado autofirmado si el global lo pide o si hay balanceador interno.
  self_signed_needed = (local.external && var.ssl_mode == "self_signed") || local.internal

  # Backends con health check (los NEG serverless no lo llevan).
  health_checked = { for k, b in var.backends : k => b if !b.serverless }

  # Rutas del URL map: solo los backends que declaran paths.
  path_backends = { for k, b in var.backends : k => b if length(b.paths) > 0 }

  external_backends = local.external ? var.backends : {}
  internal_backends = local.internal ? var.backends : {}
}

# ---------------------------------------------------------------------------
# Certificado autofirmado (proveedor tls). Para demos sin dominio: no es de confianza
# para los clientes. La llave privada queda en el estado (bucket privado y con CMEK).
# ---------------------------------------------------------------------------
resource "tls_private_key" "this" {
  count = local.self_signed_needed ? 1 : 0

  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "tls_self_signed_cert" "this" {
  count = local.self_signed_needed ? 1 : 0

  private_key_pem       = tls_private_key.this[0].private_key_pem
  dns_names             = var.domains
  validity_period_hours = var.certificate_validity_hours
  early_renewal_hours   = min(720, floor(var.certificate_validity_hours / 3))

  subject {
    common_name  = var.domains[0]
    organization = "banorte-${var.environment} (autofirmado)"
  }

  allowed_uses = ["key_encipherment", "digital_signature", "server_auth"]
}

# Un certificado en uso no se puede borrar: se crea el nuevo antes de quitar el viejo.
resource "google_compute_ssl_certificate" "self_signed" {
  count = local.external && var.ssl_mode == "self_signed" ? 1 : 0

  project     = var.project_id
  name_prefix = "${local.name}-cert-"
  private_key = tls_private_key.this[0].private_key_pem
  certificate = tls_self_signed_cert.this[0].cert_pem

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_managed_ssl_certificate" "managed" {
  count = local.external && var.ssl_mode == "managed" ? 1 : 0

  project = var.project_id
  # Sin name_prefix: el nombre cambia con los dominios para poder crear el nuevo antes de borrar el viejo.
  name = "${local.name}-cert-${substr(sha1(join(",", var.domains)), 0, 6)}"

  managed {
    domains = var.domains
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ---------------------------------------------------------------------------
# Balanceador HTTPS global (EXTERNAL_MANAGED)
# ---------------------------------------------------------------------------
resource "google_compute_global_address" "this" {
  count = local.external ? 1 : 0

  project      = var.project_id
  name         = "${local.name}-ip"
  address_type = "EXTERNAL"
  ip_version   = "IPV4"
  labels       = local.labels
}

resource "google_compute_health_check" "external" {
  for_each = local.external ? local.health_checked : {}

  project             = var.project_id
  name                = "${local.name}-${each.key}-hc"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port_specification = "USE_FIXED_PORT"
    port               = each.value.health_check.port
    request_path       = each.value.health_check.request_path
  }

  log_config {
    enable = true
  }
}

resource "google_compute_backend_service" "external" {
  for_each = local.external_backends

  project               = var.project_id
  name                  = "${local.name}-${each.key}-bes"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = each.value.serverless ? null : "HTTP"
  port_name             = each.value.serverless ? null : each.value.port_name
  timeout_sec           = 30
  health_checks         = each.value.serverless ? null : [google_compute_health_check.external[each.key].id]
  security_policy       = var.security_policy_id
  enable_cdn            = false

  log_config {
    enable      = true
    sample_rate = 1.0
  }

  backend {
    group           = each.value.group
    balancing_mode  = each.value.serverless ? null : "UTILIZATION"
    capacity_scaler = each.value.serverless ? null : 1.0
  }
}

resource "google_compute_url_map" "external" {
  count = local.external ? 1 : 0

  project         = var.project_id
  name            = "${local.name}-urlmap"
  default_service = google_compute_backend_service.external[var.default_backend].id

  dynamic "host_rule" {
    for_each = length(local.path_backends) > 0 ? [1] : []

    content {
      hosts        = ["*"]
      path_matcher = "rutas"
    }
  }

  dynamic "path_matcher" {
    for_each = length(local.path_backends) > 0 ? [1] : []

    content {
      name            = "rutas"
      default_service = google_compute_backend_service.external[var.default_backend].id

      dynamic "path_rule" {
        for_each = local.path_backends

        content {
          paths   = path_rule.value.paths
          service = google_compute_backend_service.external[path_rule.key].id
        }
      }
    }
  }
}

resource "google_compute_ssl_policy" "this" {
  count = local.external ? 1 : 0

  project         = var.project_id
  name            = "${local.name}-ssl-policy"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_target_https_proxy" "external" {
  count = local.external ? 1 : 0

  project          = var.project_id
  name             = "${local.name}-https-proxy"
  url_map          = google_compute_url_map.external[0].id
  ssl_policy       = google_compute_ssl_policy.this[0].id
  ssl_certificates = [var.ssl_mode == "managed" ? google_compute_managed_ssl_certificate.managed[0].id : google_compute_ssl_certificate.self_signed[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count = local.external ? 1 : 0

  project               = var.project_id
  name                  = "${local.name}-https-fr"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "443"
  target                = google_compute_target_https_proxy.external[0].id
  ip_address            = google_compute_global_address.this[0].id
  labels                = local.labels
}

# Puerto 80: solo redirige a HTTPS.
resource "google_compute_url_map" "redirect" {
  count = local.external && var.enable_http_redirect ? 1 : 0

  project = var.project_id
  name    = "${local.name}-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  count = local.external && var.enable_http_redirect ? 1 : 0

  project = var.project_id
  name    = "${local.name}-http-proxy"
  url_map = google_compute_url_map.redirect[0].id
}

resource "google_compute_global_forwarding_rule" "http" {
  count = local.external && var.enable_http_redirect ? 1 : 0

  project               = var.project_id
  name                  = "${local.name}-http-fr"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  port_range            = "80"
  target                = google_compute_target_http_proxy.redirect[0].id
  ip_address            = google_compute_global_address.this[0].id
  labels                = local.labels
}

# ---------------------------------------------------------------------------
# Balanceador de aplicaciones interno regional (INTERNAL_MANAGED)
# ---------------------------------------------------------------------------
resource "google_compute_region_ssl_certificate" "internal" {
  count = local.internal ? 1 : 0

  project     = var.project_id
  region      = var.region
  name_prefix = "${local.name}-icert-"
  private_key = tls_private_key.this[0].private_key_pem
  certificate = tls_self_signed_cert.this[0].cert_pem

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_region_ssl_policy" "internal" {
  count = local.internal ? 1 : 0

  project         = var.project_id
  region          = var.region
  name            = "${local.name}-ssl-policy-i"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_address" "internal" {
  count = local.internal ? 1 : 0

  project      = var.project_id
  region       = var.region
  name         = "${local.name}-iip"
  address_type = "INTERNAL"
  subnetwork   = var.subnetwork_id
  labels       = local.labels
}

resource "google_compute_region_health_check" "internal" {
  for_each = local.internal ? local.health_checked : {}

  project             = var.project_id
  region              = var.region
  name                = "${local.name}-${each.key}-ihc"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port_specification = "USE_FIXED_PORT"
    port               = each.value.health_check.port
    request_path       = each.value.health_check.request_path
  }

  log_config {
    enable = true
  }
}

resource "google_compute_region_backend_service" "internal" {
  for_each = local.internal_backends

  project               = var.project_id
  region                = var.region
  name                  = "${local.name}-${each.key}-ibes"
  load_balancing_scheme = "INTERNAL_MANAGED"
  protocol              = each.value.serverless ? null : "HTTP"
  port_name             = each.value.serverless ? null : each.value.port_name
  timeout_sec           = 30
  health_checks         = each.value.serverless ? null : [google_compute_region_health_check.internal[each.key].id]

  log_config {
    enable      = true
    sample_rate = 1.0
  }

  backend {
    group           = each.value.group
    balancing_mode  = each.value.serverless ? null : "UTILIZATION"
    capacity_scaler = each.value.serverless ? null : 1.0
  }
}

resource "google_compute_region_url_map" "internal" {
  count = local.internal ? 1 : 0

  project         = var.project_id
  region          = var.region
  name            = "${local.name}-iurlmap"
  default_service = google_compute_region_backend_service.internal[var.default_backend].id

  dynamic "host_rule" {
    for_each = length(local.path_backends) > 0 ? [1] : []

    content {
      hosts        = ["*"]
      path_matcher = "rutas"
    }
  }

  dynamic "path_matcher" {
    for_each = length(local.path_backends) > 0 ? [1] : []

    content {
      name            = "rutas"
      default_service = google_compute_region_backend_service.internal[var.default_backend].id

      dynamic "path_rule" {
        for_each = local.path_backends

        content {
          paths   = path_rule.value.paths
          service = google_compute_region_backend_service.internal[path_rule.key].id
        }
      }
    }
  }
}

resource "google_compute_region_target_https_proxy" "internal" {
  count = local.internal ? 1 : 0

  project          = var.project_id
  region           = var.region
  name             = "${local.name}-https-iproxy"
  url_map          = google_compute_region_url_map.internal[0].id
  ssl_certificates = [google_compute_region_ssl_certificate.internal[0].id]
  ssl_policy       = google_compute_region_ssl_policy.internal[0].id
}

resource "google_compute_forwarding_rule" "internal" {
  count = local.internal ? 1 : 0

  project               = var.project_id
  region                = var.region
  name                  = "${local.name}-https-ifr"
  load_balancing_scheme = "INTERNAL_MANAGED"
  port_range            = "443"
  target                = google_compute_region_target_https_proxy.internal[0].id
  network               = var.network_id
  subnetwork            = var.subnetwork_id
  ip_address            = google_compute_address.internal[0].id
  labels                = local.labels
}

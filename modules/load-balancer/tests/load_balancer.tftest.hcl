mock_provider "google" {}
mock_provider "google-beta" {}
mock_provider "tls" {}

variables {
  project_id         = "banorte-dev-app-prj"
  environment        = "dev"
  security_policy_id = "projects/banorte-dev-app-prj/global/securityPolicies/banorte-dev-app-armor"
  backends = {
    run = {
      group      = "projects/banorte-dev-app-prj/regions/us-central1/networkEndpointGroups/banorte-dev-app-run-neg"
      serverless = true
    }
    mig = {
      group = "https://www.googleapis.com/compute/v1/projects/banorte-dev-app-prj/regions/us-central1/instanceGroups/banorte-dev-app-mig"
      paths = ["/vm/*"]
    }
  }
  default_backend = "run"
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "global_https_autofirmado" {
  command = plan

  assert {
    condition     = length(google_compute_global_address.this) == 1 && google_compute_global_address.this[0].address_type == "EXTERNAL"
    error_message = "Debe existir una IP global externa."
  }

  assert {
    condition     = length(google_compute_ssl_certificate.self_signed) == 1 && length(google_compute_managed_ssl_certificate.managed) == 0
    error_message = "Con ssl_mode = self_signed debe usarse el certificado autofirmado y no el administrado."
  }

  assert {
    condition     = length(tls_private_key.this) == 1 && length(tls_self_signed_cert.this) == 1
    error_message = "El certificado autofirmado se genera con el proveedor tls."
  }

  assert {
    condition     = google_compute_global_forwarding_rule.https[0].port_range == "443" && google_compute_global_forwarding_rule.https[0].load_balancing_scheme == "EXTERNAL_MANAGED"
    error_message = "La regla de reenvío HTTPS debe usar el puerto 443 y EXTERNAL_MANAGED."
  }

  assert {
    condition     = google_compute_ssl_policy.this[0].min_tls_version == "TLS_1_2"
    error_message = "El proxy debe exigir TLS 1.2 como mínimo."
  }
}

run "cloud_armor_en_los_backends" {
  command = plan

  assert {
    condition = alltrue([
      for b in google_compute_backend_service.external :
      b.security_policy == "projects/banorte-dev-app-prj/global/securityPolicies/banorte-dev-app-armor"
    ])
    error_message = "Todos los backend services globales deben llevar la política de Cloud Armor."
  }

  assert {
    condition     = google_compute_backend_service.external["run"].health_checks == null && length(google_compute_health_check.external) == 1
    error_message = "El NEG serverless no lleva health check; el grupo de instancias sí."
  }

  assert {
    condition     = google_compute_backend_service.external["mig"].protocol == "HTTP" && one(google_compute_backend_service.external["mig"].backend).balancing_mode == "UTILIZATION"
    error_message = "El backend del grupo de instancias debe ser HTTP con balanceo UTILIZATION."
  }
}

run "urlmap_con_rutas" {
  command = plan

  assert {
    condition     = length(google_compute_url_map.external[0].path_matcher) == 1 && length(google_compute_url_map.external[0].host_rule) == 1
    error_message = "Con paths declaradas el URL map debe tener un path_matcher."
  }
}

run "redireccion_http" {
  command = plan

  assert {
    condition     = google_compute_global_forwarding_rule.http[0].port_range == "80" && google_compute_url_map.redirect[0].default_url_redirect[0].https_redirect == true
    error_message = "El puerto 80 debe redirigir a HTTPS."
  }
}

run "sin_redireccion" {
  command = plan

  variables {
    enable_http_redirect = false
  }

  assert {
    condition     = length(google_compute_global_forwarding_rule.http) == 0
    error_message = "Sin enable_http_redirect no debe existir la regla del puerto 80."
  }
}

run "certificado_administrado" {
  command = plan

  variables {
    ssl_mode = "managed"
    domains  = ["app.banorte.com.mx"]
  }

  assert {
    condition     = length(google_compute_managed_ssl_certificate.managed) == 1 && length(google_compute_ssl_certificate.self_signed) == 0 && length(tls_private_key.this) == 0
    error_message = "Con ssl_mode = managed debe usarse el certificado administrado y no generarse llave tls."
  }
}

run "interno_apagado_por_defecto" {
  command = plan

  assert {
    condition     = length(google_compute_forwarding_rule.internal) == 0 && length(google_compute_region_backend_service.internal) == 0
    error_message = "El balanceador interno es opcional y está apagado por defecto."
  }
}

run "balanceador_interno" {
  command = plan

  variables {
    enable_external = false
    enable_internal = true
    network_id      = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    subnetwork_id   = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  }

  assert {
    condition     = google_compute_forwarding_rule.internal[0].load_balancing_scheme == "INTERNAL_MANAGED" && google_compute_forwarding_rule.internal[0].port_range == "443"
    error_message = "El balanceador interno debe ser INTERNAL_MANAGED por el puerto 443."
  }

  assert {
    condition     = length(google_compute_global_address.this) == 0 && length(google_compute_global_forwarding_rule.https) == 0
    error_message = "Sin enable_external no debe haber recursos globales."
  }

  assert {
    condition     = length(google_compute_region_ssl_certificate.internal) == 1 && length(tls_self_signed_cert.this) == 1
    error_message = "El balanceador interno usa un certificado autofirmado regional."
  }

  assert {
    condition     = alltrue([for b in google_compute_region_backend_service.internal : b.load_balancing_scheme == "INTERNAL_MANAGED"])
    error_message = "Los backend services internos deben ser INTERNAL_MANAGED."
  }
}

run "interno_sin_red" {
  command = plan

  variables {
    enable_internal = true
  }

  expect_failures = [var.network_id, var.subnetwork_id]
}

run "backend_por_defecto_inexistente" {
  command = plan

  variables {
    default_backend = "no-existe"
  }

  expect_failures = [var.default_backend]
}

run "sin_backends" {
  command = plan

  variables {
    backends        = {}
    default_backend = null
  }

  expect_failures = [var.backends]
}

run "etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone" }
  }

  expect_failures = [var.labels]
}

# Política de red de una VPC: reglas por etiqueta segura y salida controlada.
# Prioridades reservadas: 1000-58999 para var.network_rules; 59000 salida
# interna; 59200 salida a las APIs de Google; 59500 salida a FQDN; 65000 niega el resto de la salida.
locals {
  network_policy_name = "banorte-${var.environment}-${var.domain}-vpc-fwp"

  network_user_rules = {
    for name, r in var.network_rules : name => {
      description = r.description != "" ? r.description : "Regla ${name}."
      priority    = r.priority
      direction   = r.direction
      action      = r.action
      source_tags = r.source_tags
      target_tags = r.target_tags
      ip_ranges   = r.ip_ranges
      fqdns       = []
      protocol    = r.protocol
      ports       = r.ports
    }
  }

  network_egress_rules = {
    for name, r in {
      egress-allow-internal = {
        enabled     = length(var.internal_cidrs) > 0
        description = "Salida hacia las redes internas."
        priority    = 59000
        action      = "allow"
        ip_ranges   = var.internal_cidrs
        fqdns       = []
        protocol    = "all"
        ports       = []
      }
      egress-allow-google-apis = {
        enabled     = length(var.google_apis_cidrs) > 0
        description = "Salida a las APIs de Google por Private Google Access."
        priority    = 59200
        action      = "allow"
        ip_ranges   = var.google_apis_cidrs
        fqdns       = []
        protocol    = "tcp"
        ports       = ["443"]
      }
      egress-allow-fqdns = {
        enabled     = length(var.egress_allowed_fqdns) > 0
        description = "Salida solo a los FQDN permitidos."
        priority    = 59500
        action      = "allow"
        ip_ranges   = []
        fqdns       = var.egress_allowed_fqdns
        protocol    = "tcp"
        ports       = var.egress_allowed_ports
      }
      egress-deny-all = {
        enabled     = true
        description = "Niega el resto de la salida."
        priority    = 65000
        action      = "deny"
        ip_ranges   = ["0.0.0.0/0"]
        fqdns       = []
        protocol    = "all"
        ports       = []
      }
      } : name => {
      description = r.description
      priority    = r.priority
      direction   = "EGRESS"
      action      = r.action
      source_tags = []
      target_tags = []
      ip_ranges   = r.ip_ranges
      fqdns       = r.fqdns
      protocol    = r.protocol
      ports       = r.ports
    } if r.enabled
  }

  network_rules_all = var.enable_network_policy ? merge(local.network_user_rules, local.network_egress_rules) : {}
}

resource "google_compute_network_firewall_policy" "this" {
  count = var.enable_network_policy ? 1 : 0

  project     = var.project_id
  name        = local.network_policy_name
  description = "Política de red de ${var.environment}: reglas por etiqueta segura y salida solo a destinos permitidos."
}

resource "google_compute_network_firewall_policy_rule" "this" {
  for_each = local.network_rules_all

  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.this[0].name
  rule_name       = each.key
  description     = each.value.description
  priority        = each.value.priority
  direction       = each.value.direction
  action          = each.value.action
  enable_logging  = true

  match {
    src_ip_ranges  = each.value.direction == "INGRESS" && length(each.value.ip_ranges) > 0 ? each.value.ip_ranges : null
    dest_ip_ranges = each.value.direction == "EGRESS" && length(each.value.ip_ranges) > 0 ? each.value.ip_ranges : null
    dest_fqdns     = length(each.value.fqdns) > 0 ? each.value.fqdns : null

    layer4_configs {
      ip_protocol = each.value.protocol
      ports       = length(each.value.ports) > 0 ? each.value.ports : null
    }

    dynamic "src_secure_tags" {
      for_each = each.value.source_tags
      content {
        name = google_tags_tag_value.this[src_secure_tags.value].id
      }
    }
  }

  dynamic "target_secure_tags" {
    for_each = each.value.target_tags
    content {
      name = google_tags_tag_value.this[target_secure_tags.value].id
    }
  }
}

# La asociación va al final: la política no rige hasta tener todas sus reglas.
resource "google_compute_network_firewall_policy_association" "this" {
  count = var.enable_network_policy ? 1 : 0

  project           = var.project_id
  name              = "${local.network_policy_name}-assoc"
  attachment_target = var.network_id
  firewall_policy   = google_compute_network_firewall_policy.this[0].name

  depends_on = [google_compute_network_firewall_policy_rule.this]
}

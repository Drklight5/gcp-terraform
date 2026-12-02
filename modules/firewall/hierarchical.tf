# Política jerárquica: se evalúa antes que cualquier política de red. Una regla
# allow o deny aquí termina la evaluación; goto_next la delega a la VPC.
locals {
  hierarchical_policy_name = "banorte-${var.environment}-${var.domain}-org-fwp"

  # Rangos fijos de Google: health checks e Identity-Aware Proxy (TCP forwarding).
  health_check_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  iap_ranges          = ["35.235.240.0/20"]

  hierarchical_rules_all = {
    allow-health-checks = {
      enabled     = true
      priority    = 1000
      action      = "allow"
      description = "Health checks de Google."
      src_ranges  = local.health_check_ranges
      target_tags = []
      protocol    = "tcp"
      ports       = var.health_check_ports
    }
    allow-iap-admin = {
      enabled     = true
      priority    = 1100
      action      = "allow"
      description = "Administración por SSH y RDP a través de IAP."
      src_ranges  = local.iap_ranges
      target_tags = var.iap_target_tags
      protocol    = "tcp"
      ports       = ["22", "3389"]
    }
    allow-onprem = {
      enabled     = length(var.onprem_allowed_tags) > 0
      priority    = 1200
      action      = "allow"
      description = "Tráfico desde on-premises hacia las etiquetas permitidas."
      src_ranges  = var.onprem_cidrs
      target_tags = var.onprem_allowed_tags
      protocol    = "tcp"
      ports       = var.onprem_allowed_ports
    }
    default-deny-ingress = {
      enabled     = true
      priority    = 65000
      action      = var.hierarchical_default_action
      description = "Niega por defecto la entrada que ninguna regla anterior permitió."
      src_ranges  = ["0.0.0.0/0"]
      target_tags = []
      protocol    = "all"
      ports       = []
    }
  }

  hierarchical_rules = var.enable_hierarchical_policy ? {
    for name, r in local.hierarchical_rules_all : name => r if r.enabled
  } : {}
}

resource "google_compute_firewall_policy" "hierarchical" {
  count = var.enable_hierarchical_policy ? 1 : 0

  parent      = var.parent
  short_name  = local.hierarchical_policy_name
  description = "Política jerárquica de ${var.environment}: niega la entrada por defecto, con health checks, IAP y on-premises permitidos."
}

resource "google_compute_firewall_policy_rule" "hierarchical" {
  for_each = local.hierarchical_rules

  firewall_policy = google_compute_firewall_policy.hierarchical[0].name
  description     = each.value.description
  priority        = each.value.priority
  direction       = "INGRESS"
  action          = each.value.action
  # La API rechaza enable_logging en una regla goto_next.
  enable_logging = each.value.action != "goto_next"

  match {
    src_ip_ranges = each.value.src_ranges

    layer4_configs {
      ip_protocol = each.value.protocol
      ports       = length(each.value.ports) > 0 ? each.value.ports : null
    }
  }

  dynamic "target_secure_tags" {
    for_each = each.value.target_tags
    content {
      name = local.tag_value_ids[target_secure_tags.value]
    }
  }
}

# La asociación va al final: la política no rige hasta tener todas sus reglas.
resource "google_compute_firewall_policy_association" "hierarchical" {
  count = var.enable_hierarchical_policy ? 1 : 0

  name              = "${local.hierarchical_policy_name}-assoc"
  attachment_target = var.parent
  firewall_policy   = google_compute_firewall_policy.hierarchical[0].name

  depends_on = [google_compute_firewall_policy_rule.hierarchical]
}

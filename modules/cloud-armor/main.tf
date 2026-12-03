locals {
  name = "banorte-${var.environment}-${var.domain}-armor"

  # Reglas WAF preconfiguradas de OWASP (ModSecurity CRS 3.3). Prioridad -> regla.
  waf_rules = {
    sqli = { priority = 1000, expression = "sqli-v33-stable", description = "OWASP: inyección SQL" }
    xss  = { priority = 1100, expression = "xss-v33-stable", description = "OWASP: cross-site scripting" }
    lfi  = { priority = 1200, expression = "lfi-v33-stable", description = "OWASP: inclusión local de archivos" }
    rce  = { priority = 1300, expression = "rce-v33-stable", description = "OWASP: ejecución remota de comandos" }
  }
}

resource "google_compute_security_policy" "this" {
  #checkov:skip=CKV2_GCP_12:La política se adjunta a los backend services desde el módulo load-balancer; checkov no ve ese vínculo desde aquí.
  provider = google-beta

  project     = var.project_id
  name        = local.name
  description = "WAF OWASP y límite de peticiones para los balanceadores de banorte-${var.environment}."
  type        = "CLOUD_ARMOR"

  advanced_options_config {
    json_parsing = "STANDARD"
    log_level    = "VERBOSE"
  }

  dynamic "adaptive_protection_config" {
    for_each = var.enable_adaptive_protection ? [1] : []

    content {
      layer_7_ddos_defense_config {
        enable = true
      }
    }
  }

  # Log4Shell: la regla cve-canary del CIS (CKV_GCP_106).
  rule {
    action      = "deny(403)"
    priority    = 900
    description = "CVE canary: búsquedas JNDI de Log4j"
    preview     = var.preview

    match {
      expr {
        expression = "evaluatePreconfiguredExpr('cve-canary')"
      }
    }
  }

  dynamic "rule" {
    for_each = local.waf_rules

    content {
      action      = "deny(403)"
      priority    = rule.value.priority
      description = rule.value.description
      preview     = var.preview

      match {
        expr {
          expression = "evaluatePreconfiguredWaf('${rule.value.expression}', {'sensitivity': ${var.owasp_sensitivity}})"
        }
      }
    }
  }

  # Quien excede el umbral queda bloqueado ban_duration_sec; mientras tanto recibe 429.
  rule {
    action      = "rate_based_ban"
    priority    = 2000
    description = "Límite de peticiones por IP con bloqueo temporal"
    preview     = var.preview

    match {
      versioned_expr = "SRC_IPS_V1"

      config {
        src_ip_ranges = ["*"]
      }
    }

    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"

      rate_limit_threshold {
        count        = var.rate_limit.count
        interval_sec = var.rate_limit.interval_sec
      }

      ban_threshold {
        count        = var.rate_limit.ban_threshold_count
        interval_sec = var.rate_limit.ban_threshold_interval_sec
      }

      ban_duration_sec = var.rate_limit.ban_duration_sec
    }
  }

  # Regla por defecto: lo que no coincide con nada de lo anterior pasa.
  rule {
    action      = "allow"
    priority    = 2147483647
    description = "Regla por defecto"

    match {
      versioned_expr = "SRC_IPS_V1"

      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}

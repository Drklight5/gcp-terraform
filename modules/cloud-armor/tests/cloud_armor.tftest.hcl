mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-dev-app-prj"
  environment = "dev"
}

run "reglas_owasp" {
  command = plan

  assert {
    condition = alltrue([
      for f in ["sqli-v33-stable", "xss-v33-stable", "lfi-v33-stable", "rce-v33-stable"] :
      anytrue([for e in flatten([for r in google_compute_security_policy.this.rule : [for x in r.match[0].expr : x.expression]]) : strcontains(e, f)])
    ])
    error_message = "Deben existir las reglas OWASP sqli, xss, lfi y rce."
  }

  assert {
    condition = alltrue([
      for r in google_compute_security_policy.this.rule :
      r.action == "deny(403)" if length(r.match[0].expr) > 0
    ])
    error_message = "Las reglas WAF deben responder 403."
  }

  assert {
    condition     = anytrue([for e in flatten([for r in google_compute_security_policy.this.rule : [for x in r.match[0].expr : x.expression]]) : strcontains(e, "cve-canary")])
    error_message = "Debe existir la regla cve-canary (Log4Shell)."
  }
}

run "rate_based_ban" {
  command = plan

  assert {
    condition     = length([for r in google_compute_security_policy.this.rule : r if r.action == "rate_based_ban"]) == 1
    error_message = "Debe haber exactamente una regla rate_based_ban."
  }

  assert {
    condition = alltrue([
      for r in google_compute_security_policy.this.rule :
      r.rate_limit_options[0].exceed_action == "deny(429)" && r.rate_limit_options[0].ban_duration_sec == 300 && r.rate_limit_options[0].rate_limit_threshold[0].count == 100
      if r.action == "rate_based_ban"
    ])
    error_message = "El rate_based_ban debe usar los valores por defecto: 100 por 60 s y bloqueo de 300 s."
  }
}

run "regla_por_defecto_permite" {
  command = plan

  assert {
    condition     = length([for r in google_compute_security_policy.this.rule : r if r.priority == 2147483647 && r.action == "allow"]) == 1
    error_message = "La regla por defecto (prioridad 2147483647) debe permitir el tráfico."
  }

  assert {
    condition     = google_compute_security_policy.this.name == "banorte-dev-app-armor"
    error_message = "El nombre debe ser banorte-<entorno>-<dominio>-armor."
  }
}

run "vista_previa" {
  command = plan

  variables {
    preview = true
  }

  assert {
    condition     = alltrue([for r in google_compute_security_policy.this.rule : r.preview if r.priority != 2147483647])
    error_message = "Con preview = true todas las reglas, salvo la de por defecto, deben quedar en vista previa."
  }
}

run "intervalo_invalido" {
  command = plan

  variables {
    rate_limit = { interval_sec = 45 }
  }

  expect_failures = [var.rate_limit]
}

run "entorno_invalido" {
  command = plan

  variables {
    environment = "sandbox"
  }

  expect_failures = [var.environment]
}

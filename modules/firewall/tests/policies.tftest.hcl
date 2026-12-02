mock_provider "google" {
  mock_resource "google_tags_tag_key" {
    defaults = {
      id = "tagKeys/111111111111"
    }
  }
  mock_resource "google_tags_tag_value" {
    defaults = {
      id = "tagValues/222222222222"
    }
  }
}
mock_provider "google-beta" {}

variables {
  parent      = "organizations/123456789012"
  environment = "dev"
  domain      = "net"
}

run "politicas_desactivadas_por_defecto" {
  command = plan

  assert {
    condition = (
      length(google_compute_firewall_policy.hierarchical) == 0 &&
      length(google_compute_firewall_policy_association.hierarchical) == 0 &&
      length(google_compute_firewall_policy_rule.hierarchical) == 0 &&
      length(google_compute_network_firewall_policy.this) == 0 &&
      length(google_compute_network_firewall_policy_association.this) == 0 &&
      length(google_compute_network_firewall_policy_rule.this) == 0
    )
    error_message = "Sin activar las políticas, el módulo solo crea las etiquetas."
  }
}

run "jerarquica_basica" {
  command = plan

  variables {
    enable_hierarchical_policy = true
  }

  assert {
    condition     = google_compute_firewall_policy.hierarchical[0].parent == "organizations/123456789012"
    error_message = "La política jerárquica debe colgar de la organización."
  }

  assert {
    condition     = google_compute_firewall_policy.hierarchical[0].short_name == "banorte-dev-net-org-fwp"
    error_message = "La política no sigue la convención de nombres."
  }

  assert {
    condition     = google_compute_firewall_policy_association.hierarchical[0].attachment_target == "organizations/123456789012"
    error_message = "La política debe asociarse a la organización."
  }

  assert {
    condition     = toset(keys(google_compute_firewall_policy_rule.hierarchical)) == toset(["allow-health-checks", "allow-iap-admin", "default-deny-ingress"])
    error_message = "Sin onprem_allowed_tags no se crea la regla de on-premises."
  }

  assert {
    condition     = alltrue([for r in values(google_compute_firewall_policy_rule.hierarchical) : r.enable_logging == true && r.direction == "INGRESS"])
    error_message = "Todas las reglas jerárquicas deben tener logs y ser de entrada."
  }

  assert {
    condition     = toset(google_compute_firewall_policy_rule.hierarchical["allow-health-checks"].match[0].src_ip_ranges) == toset(["35.191.0.0/16", "130.211.0.0/22"])
    error_message = "Los health checks deben venir de los rangos de Google."
  }

  assert {
    condition     = toset(google_compute_firewall_policy_rule.hierarchical["allow-iap-admin"].match[0].src_ip_ranges) == toset(["35.235.240.0/20"]) && google_compute_firewall_policy_rule.hierarchical["allow-iap-admin"].match[0].layer4_configs[0].ports == tolist(["22", "3389"])
    error_message = "IAP debe permitir 22 y 3389 desde 35.235.240.0/20."
  }

  assert {
    condition     = google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].action == "deny" && google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].priority == 65000
    error_message = "La regla final debe negar la entrada con la prioridad más baja."
  }

  assert {
    condition     = alltrue([for name, r in google_compute_firewall_policy_rule.hierarchical : name == "default-deny-ingress" || r.priority < google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].priority])
    error_message = "Ninguna regla puede evaluarse después de la que niega por defecto."
  }

  assert {
    condition     = length(google_compute_firewall_policy_rule.hierarchical["allow-iap-admin"].target_secure_tags) == 0
    error_message = "Sin iap_target_tags, IAP aplica a todas las VM."
  }
}

run "jerarquica_onprem_hacia_etiquetas" {
  command = plan

  variables {
    enable_hierarchical_policy = true
    onprem_allowed_tags        = ["web", "admin"]
    onprem_allowed_ports       = ["443"]
    iap_target_tags            = ["admin"]
  }

  assert {
    condition     = toset(google_compute_firewall_policy_rule.hierarchical["allow-onprem"].match[0].src_ip_ranges) == toset(["192.168.0.0/16"])
    error_message = "El origen on-premises por defecto es 192.168.0.0/16."
  }

  assert {
    condition     = length(google_compute_firewall_policy_rule.hierarchical["allow-onprem"].target_secure_tags) == 2
    error_message = "La regla de on-premises debe apuntar a las dos etiquetas indicadas."
  }

  assert {
    condition     = length(google_compute_firewall_policy_rule.hierarchical["allow-iap-admin"].target_secure_tags) == 1
    error_message = "IAP debe limitarse a la etiqueta admin."
  }

  assert {
    condition     = google_compute_firewall_policy_rule.hierarchical["allow-onprem"].priority < google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].priority
    error_message = "La regla de on-premises debe evaluarse antes que la que niega por defecto."
  }
}

run "jerarquica_delega_con_goto_next" {
  command = plan

  variables {
    enable_hierarchical_policy  = true
    hierarchical_default_action = "goto_next"
  }

  assert {
    condition     = google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].action == "goto_next"
    error_message = "hierarchical_default_action debe cambiar la acción final."
  }

  assert {
    condition     = google_compute_firewall_policy_rule.hierarchical["default-deny-ingress"].enable_logging == false && google_compute_firewall_policy_rule.hierarchical["allow-health-checks"].enable_logging == true
    error_message = "goto_next no admite logs; las demás reglas sí los llevan."
  }
}

run "red_basica_niega_salida" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  }

  assert {
    condition     = google_compute_network_firewall_policy.this[0].name == "banorte-dev-net-vpc-fwp"
    error_message = "La política de red no sigue la convención de nombres."
  }

  assert {
    condition     = google_compute_network_firewall_policy_association.this[0].attachment_target == "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    error_message = "La política debe asociarse a la VPC indicada."
  }

  assert {
    condition     = toset(keys(google_compute_network_firewall_policy_rule.this)) == toset(["egress-allow-internal", "egress-allow-google-apis", "egress-deny-all"])
    error_message = "Sin FQDN ni reglas por etiqueta solo hay salida interna, a las APIs de Google y la negación final."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["egress-deny-all"].action == "deny" && google_compute_network_firewall_policy_rule.this["egress-deny-all"].direction == "EGRESS" && google_compute_network_firewall_policy_rule.this["egress-deny-all"].priority == 65000
    error_message = "La regla final debe negar la salida."
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["egress-deny-all"].match[0].dest_ip_ranges) == toset(["0.0.0.0/0"])
    error_message = "La regla final debe cubrir todo destino."
  }

  assert {
    condition     = alltrue([for r in values(google_compute_network_firewall_policy_rule.this) : r.enable_logging == true])
    error_message = "Todas las reglas de red deben tener logs."
  }
}

run "red_salida_solo_a_fqdn_y_reglas_por_etiqueta" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    egress_allowed_fqdns  = ["api.example.com", "registry.example.com"]
    network_rules = {
      web-a-app = {
        priority    = 1000
        source_tags = ["web"]
        target_tags = ["app"]
        ports       = ["8080"]
      }
      app-a-db = {
        priority    = 1100
        source_tags = ["app"]
        target_tags = ["db"]
        ports       = ["5432"]
      }
    }
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["egress-allow-fqdns"].match[0].dest_fqdns) == toset(["api.example.com", "registry.example.com"])
    error_message = "La salida debe limitarse a los FQDN configurados."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["egress-allow-fqdns"].match[0].layer4_configs[0].ports == tolist(["443"])
    error_message = "La salida a FQDN debe ser por 443 por defecto."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["egress-allow-fqdns"].priority < google_compute_network_firewall_policy_rule.this["egress-deny-all"].priority
    error_message = "Los FQDN deben evaluarse antes que la negación final."
  }

  assert {
    condition     = length(google_compute_network_firewall_policy_rule.this["web-a-app"].match[0].src_secure_tags) == 1 && length(google_compute_network_firewall_policy_rule.this["web-a-app"].target_secure_tags) == 1
    error_message = "web-a-app debe usar una etiqueta de origen y una de destino."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["app-a-db"].match[0].layer4_configs[0].ports == tolist(["5432"])
    error_message = "app-a-db debe permitir 5432."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["web-a-app"].direction == "INGRESS" && google_compute_network_firewall_policy_rule.this["web-a-app"].action == "allow"
    error_message = "Por defecto las reglas por etiqueta permiten entrada."
  }
}

run "red_sin_salida_interna" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    internal_cidrs        = []
  }

  assert {
    condition     = toset(keys(google_compute_network_firewall_policy_rule.this)) == toset(["egress-allow-google-apis", "egress-deny-all"])
    error_message = "Sin internal_cidrs quedan las APIs de Google y la negación final."
  }
}

run "red_salida_a_apis_de_google" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].match[0].dest_ip_ranges) == toset(["199.36.153.4/30"])
    error_message = "Por defecto la salida a las APIs de Google es hacia restricted.googleapis.com (199.36.153.4/30)."
  }

  assert {
    condition = (
      google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].action == "allow" &&
      google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].direction == "EGRESS" &&
      google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].match[0].layer4_configs[0].ip_protocol == "tcp" &&
      google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].match[0].layer4_configs[0].ports == tolist(["443"])
    )
    error_message = "La salida a las APIs de Google debe ser allow, de salida, TCP 443."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].enable_logging == true
    error_message = "La regla de las APIs de Google debe tener logs."
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].priority < google_compute_network_firewall_policy_rule.this["egress-deny-all"].priority
    error_message = "Las APIs de Google deben evaluarse antes que la negación final."
  }
}

run "red_apis_de_google_personalizadas" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    google_apis_cidrs     = ["199.36.153.8/30"]
  }

  assert {
    condition     = toset(google_compute_network_firewall_policy_rule.this["egress-allow-google-apis"].match[0].dest_ip_ranges) == toset(["199.36.153.8/30"])
    error_message = "google_apis_cidrs debe reemplazar el CIDR por defecto."
  }
}

run "red_sin_apis_de_google" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    google_apis_cidrs     = []
  }

  assert {
    condition     = !contains(keys(google_compute_network_firewall_policy_rule.this), "egress-allow-google-apis")
    error_message = "Con google_apis_cidrs = [] no debe crearse la regla."
  }

  assert {
    condition     = toset(keys(google_compute_network_firewall_policy_rule.this)) == toset(["egress-allow-internal", "egress-deny-all"])
    error_message = "Sin APIs de Google solo quedan la salida interna y la negación final."
  }
}

run "ambas_politicas_exponen_ids" {
  command = apply

  variables {
    enable_hierarchical_policy = true
    enable_network_policy      = true
    project_id                 = "banorte-common-lab"
    network_id                 = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  }

  assert {
    condition     = output.hierarchical_policy_id != null && output.network_policy_id != null
    error_message = "Las salidas deben exponer los IDs de ambas políticas."
  }
}

run "salidas_nulas_sin_politicas" {
  command = apply

  assert {
    condition     = output.hierarchical_policy_id == null && output.network_policy_id == null
    error_message = "Sin políticas, las salidas deben ser null."
  }
}

run "rechaza_jerarquica_con_parent_de_proyecto" {
  command = plan

  variables {
    parent                     = "projects/banorte-common-lab"
    enable_hierarchical_policy = true
  }

  expect_failures = [var.enable_hierarchical_policy]
}

run "rechaza_jerarquica_con_etiqueta_de_una_red" {
  command = plan

  variables {
    network                    = "banorte-dev-net-host/banorte-dev-net-vpc"
    enable_hierarchical_policy = true
  }

  expect_failures = [var.enable_hierarchical_policy]
}

run "rechaza_red_sin_proyecto_ni_vpc" {
  command = plan

  variables {
    enable_network_policy = true
  }

  expect_failures = [var.enable_network_policy]
}

run "rechaza_accion_final_invalida" {
  command = plan

  variables {
    hierarchical_default_action = "allow"
  }

  expect_failures = [var.hierarchical_default_action]
}

run "rechaza_etiqueta_inexistente_en_onprem" {
  command = plan

  variables {
    onprem_allowed_tags = ["batch"]
  }

  expect_failures = [var.onprem_allowed_tags]
}

run "rechaza_regla_con_etiqueta_inexistente" {
  command = plan

  variables {
    network_rules = {
      mala = { priority = 1000, source_tags = ["batch"] }
    }
  }

  expect_failures = [var.network_rules]
}

run "rechaza_regla_con_prioridad_reservada" {
  command = plan

  variables {
    network_rules = {
      mala = { priority = 59000, source_tags = ["web"] }
    }
  }

  expect_failures = [var.network_rules]
}

run "rechaza_salida_con_etiqueta_de_origen" {
  command = plan

  variables {
    network_rules = {
      mala = { priority = 1000, direction = "EGRESS", source_tags = ["web"], ip_ranges = ["10.0.0.0/8"] }
    }
  }

  expect_failures = [var.network_rules]
}

run "rechaza_fqdn_invalido" {
  command = plan

  variables {
    egress_allowed_fqdns = ["https://example.com"]
  }

  expect_failures = [var.egress_allowed_fqdns]
}

run "rechaza_fqdn_con_comodin_al_inicio" {
  command = plan

  variables {
    egress_allowed_fqdns = ["*.googleapis.com"]
  }

  expect_failures = [var.egress_allowed_fqdns]
}

run "rechaza_fqdn_con_comodin_en_medio" {
  command = plan

  variables {
    egress_allowed_fqdns = ["api.example.com", "api.*.example.com"]
  }

  expect_failures = [var.egress_allowed_fqdns]
}

run "rechaza_fqdn_solo_comodin" {
  command = plan

  variables {
    egress_allowed_fqdns = ["*"]
  }

  expect_failures = [var.egress_allowed_fqdns]
}

run "sin_fqdn_no_crea_regla_de_fqdn" {
  command = plan

  variables {
    enable_network_policy = true
    project_id            = "banorte-common-lab"
    network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    egress_allowed_fqdns  = []
  }

  assert {
    condition     = !contains(keys(google_compute_network_firewall_policy_rule.this), "egress-allow-fqdns")
    error_message = "Con la lista de FQDN vacía no debe crearse egress-allow-fqdns."
  }

  assert {
    condition     = contains(keys(google_compute_network_firewall_policy_rule.this), "egress-allow-google-apis")
    error_message = "Las APIs de Google deben seguir saliendo por google_apis_cidrs."
  }
}

run "rechaza_cidr_onprem_invalido" {
  command = plan

  variables {
    onprem_cidrs = ["192.168.0.0"]
  }

  expect_failures = [var.onprem_cidrs]
}

run "rechaza_cidr_de_apis_de_google_invalido" {
  command = plan

  variables {
    google_apis_cidrs = ["restricted.googleapis.com"]
  }

  expect_failures = [var.google_apis_cidrs]
}

# Con las etiquetas de 1-org (tag_value_ids) el módulo no crea llave ni valores y
# las reglas apuntan a esos IDs.
run "etiquetas_existentes_no_se_crean" {
  command = plan

  variables {
    existing_tag_value_ids = {
      web   = "tagValues/1001"
      app   = "tagValues/1002"
      db    = "tagValues/1003"
      admin = "tagValues/1004"
    }
    enable_hierarchical_policy = true
    iap_target_tags            = ["admin"]
    enable_network_policy      = true
    project_id                 = "banorte-test-project"
    network_id                 = "projects/banorte-test-project/global/networks/banorte-dev-net-vpc"
    network_rules = {
      web-a-app = {
        priority    = 1000
        source_tags = ["web"]
        target_tags = ["app"]
        ports       = ["8080"]
      }
    }
  }

  assert {
    condition     = length(google_tags_tag_key.this) == 0 && length(google_tags_tag_value.this) == 0
    error_message = "Con existing_tag_value_ids no debe crear la llave ni los valores."
  }

  assert {
    condition     = output.tag_key_id == null && output.tag_value_ids["web"] == "tagValues/1001"
    error_message = "tag_value_ids debe devolver los IDs existentes y tag_key_id null."
  }

  assert {
    condition     = [for t in google_compute_firewall_policy_rule.hierarchical["allow-iap-admin"].target_secure_tags : t.name] == ["tagValues/1004"]
    error_message = "La regla jerárquica debe apuntar al ID existente de admin."
  }

  assert {
    condition = (
      [for t in google_compute_network_firewall_policy_rule.this["web-a-app"].match[0].src_secure_tags : t.name] == ["tagValues/1001"] &&
      [for t in google_compute_network_firewall_policy_rule.this["web-a-app"].target_secure_tags : t.name] == ["tagValues/1002"]
    )
    error_message = "La regla de red debe apuntar a los IDs existentes de web y app."
  }
}

run "rechaza_etiquetas_existentes_incompletas" {
  command = plan

  variables {
    existing_tag_value_ids = {
      web = "tagValues/1001"
    }
  }

  expect_failures = [var.existing_tag_value_ids]
}

run "rechaza_etiquetas_existentes_con_formato_invalido" {
  command = plan

  variables {
    existing_tag_value_ids = {
      web   = "tagValues/1001"
      app   = "tagValues/1002"
      db    = "tagValues/1003"
      admin = "admin"
    }
  }

  expect_failures = [var.existing_tag_value_ids]
}

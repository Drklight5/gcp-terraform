mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  access_policy_id = "123456789012"
  environment      = "common"
  domain           = "sec"
  resources        = ["projects/111111111111", "projects/222222222222"]

  ingress_policies = [
    {
      title = "kms-y-secretos-de-common-security"
      from = {
        identities = ["serviceAccount:app@banorte-dev-app-prj.iam.gserviceaccount.com"]
      }
      to = {
        resources = ["projects/111111111111"]
        operations = [
          {
            service_name     = "cloudkms.googleapis.com"
            method_selectors = [{ method = "*" }]
          },
          {
            service_name     = "secretmanager.googleapis.com"
            method_selectors = [{ method = "*" }]
          },
        ]
      }
    },
  ]
}

run "dry_run_por_defecto" {
  command = plan

  assert {
    condition     = google_access_context_manager_service_perimeter.this.use_explicit_dry_run_spec == true
    error_message = "El perímetro debe usar la especificación explícita de dry run."
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.spec) == 1 && length(google_access_context_manager_service_perimeter.this.status) == 0
    error_message = "Sin enforce la configuración debe ir solo en spec."
  }

  assert {
    condition     = output.mode == "dry_run"
    error_message = "El modo por defecto es dry_run."
  }
}

run "nombres" {
  command = plan

  assert {
    condition     = google_access_context_manager_service_perimeter.this.name == "accessPolicies/123456789012/servicePerimeters/banorte_common_sec_perimeter"
    error_message = "El nombre del perímetro debe usar guion bajo y la política indicada."
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.parent == "accessPolicies/123456789012" && google_access_context_manager_service_perimeter.this.title == "banorte-common-sec-perimeter"
    error_message = "Padre o título incorrectos."
  }
}

run "configuracion_en_spec" {
  command = plan

  assert {
    condition     = toset(google_access_context_manager_service_perimeter.this.spec[0].resources) == toset(["projects/111111111111", "projects/222222222222"])
    error_message = "Los proyectos deben estar en spec."
  }

  assert {
    condition     = toset(google_access_context_manager_service_perimeter.this.spec[0].restricted_services) == toset(["cloudkms.googleapis.com", "secretmanager.googleapis.com"])
    error_message = "Por defecto se protegen KMS y Secret Manager."
  }
}

run "regla_de_entrada_para_kms_y_secretos" {
  command = plan

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies) == 1
    error_message = "Se espera una regla de entrada."
  }

  assert {
    condition     = toset(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies[0].ingress_to[0].resources) == toset(["projects/111111111111"])
    error_message = "La regla debe apuntar al proyecto common-security."
  }

  assert {
    condition     = toset([for o in google_access_context_manager_service_perimeter.this.spec[0].ingress_policies[0].ingress_to[0].operations : o.service_name]) == toset(["cloudkms.googleapis.com", "secretmanager.googleapis.com"])
    error_message = "La regla debe cubrir KMS y Secret Manager."
  }

  assert {
    condition     = toset(google_access_context_manager_service_perimeter.this.spec[0].ingress_policies[0].ingress_from[0].identities) == toset(["serviceAccount:app@banorte-dev-app-prj.iam.gserviceaccount.com"])
    error_message = "La regla debe permitir a la cuenta indicada."
  }
}

run "enforce_pasa_la_configuracion_a_status" {
  command = plan

  variables {
    enforce = true
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.status) == 1 && length(google_access_context_manager_service_perimeter.this.spec) == 0
    error_message = "Con enforce la configuración debe ir en status y no en spec."
  }

  assert {
    condition     = length(google_access_context_manager_service_perimeter.this.status[0].ingress_policies) == 1 && toset(google_access_context_manager_service_perimeter.this.status[0].resources) == toset(["projects/111111111111", "projects/222222222222"])
    error_message = "Status debe tener los mismos proyectos y reglas."
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.use_explicit_dry_run_spec == true && output.mode == "enforced"
    error_message = "use_explicit_dry_run_spec se mantiene y el modo es enforced."
  }
}

run "regla_con_nivel_de_acceso" {
  command = plan

  variables {
    access_levels = ["accessPolicies/123456789012/accessLevels/oficinas"]
    ingress_policies = [
      {
        from = {
          sources = [{ access_level = "accessPolicies/123456789012/accessLevels/oficinas" }]
        }
        to = {
          resources  = ["*"]
          operations = [{ service_name = "cloudkms.googleapis.com", method_selectors = [{ permission = "cloudkms.cryptoKeyVersions.useToEncrypt" }] }]
        }
      },
    ]
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.spec[0].ingress_policies[0].ingress_from[0].sources[0].access_level == "accessPolicies/123456789012/accessLevels/oficinas"
    error_message = "La regla debe admitir un nivel de acceso como origen."
  }
}

run "acepta_id_con_prefijo" {
  command = plan

  variables {
    access_policy_id = "accessPolicies/123456789012"
  }

  assert {
    condition     = google_access_context_manager_service_perimeter.this.parent == "accessPolicies/123456789012"
    error_message = "access_policy_id con prefijo no debe duplicarlo."
  }
}

run "rechaza_politica_invalida" {
  command = plan

  variables {
    access_policy_id = "mi-politica"
  }

  expect_failures = [var.access_policy_id]
}

run "rechaza_proyecto_por_id" {
  command = plan

  variables {
    resources = ["projects/banorte-dev-app-prj"]
  }

  expect_failures = [var.resources]
}

run "rechaza_servicio_invalido" {
  command = plan

  variables {
    restricted_services = ["kms"]
  }

  expect_failures = [var.restricted_services]
}

run "rechaza_regla_sin_origen" {
  command = plan

  variables {
    ingress_policies = [
      {
        from = {}
        to = {
          resources  = ["projects/111111111111"]
          operations = [{ service_name = "cloudkms.googleapis.com" }]
        }
      },
    ]
  }

  expect_failures = [var.ingress_policies]
}

run "rechaza_identidad_sin_prefijo" {
  command = plan

  variables {
    ingress_policies = [
      {
        from = { identities = ["app@banorte-dev-app-prj.iam.gserviceaccount.com"] }
        to = {
          resources  = ["projects/111111111111"]
          operations = [{ service_name = "cloudkms.googleapis.com" }]
        }
      },
    ]
  }

  expect_failures = [var.ingress_policies]
}

run "rechaza_regla_sin_operaciones" {
  command = plan

  variables {
    ingress_policies = [
      {
        from = { identity_type = "ANY_SERVICE_ACCOUNT" }
        to   = { resources = ["projects/111111111111"] }
      },
    ]
  }

  expect_failures = [var.ingress_policies]
}

run "rechaza_source_con_dos_campos" {
  command = plan

  variables {
    ingress_policies = [
      {
        from = { sources = [{ access_level = "accessPolicies/123456789012/accessLevels/a", resource = "projects/222222222222" }] }
        to = {
          resources  = ["projects/111111111111"]
          operations = [{ service_name = "cloudkms.googleapis.com" }]
        }
      },
    ]
  }

  expect_failures = [var.ingress_policies]
}

mock_provider "google" {}
mock_provider "google-beta" {}
mock_provider "time" {}

# El estado remoto de 0-bootstrap y 1-org no existe en las pruebas.
override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      seed_project_id = "terraform-bnt"
      service_accounts = {
        org       = "sa-tf-org@terraform-bnt.iam.gserviceaccount.com"
        security  = "sa-tf-security@terraform-bnt.iam.gserviceaccount.com"
        networks  = "sa-tf-networks@terraform-bnt.iam.gserviceaccount.com"
        projects  = "sa-tf-projects@terraform-bnt.iam.gserviceaccount.com"
        workloads = "sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"
      }
    }
  }
}

# Disposición single de 1-org: todas las claves apuntan al proyecto único.
override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      project_ids = {
        common_net_hub  = "banorte-common-lab"
        common_logging  = "banorte-common-lab"
        common_security = "banorte-common-lab"
        common_backup   = "banorte-common-lab"
        dev_net_spoke   = "banorte-common-lab"
        qa_net_spoke    = "banorte-common-lab"
        prod_net_spoke  = "banorte-common-lab"
      }
      project_numbers = {
        common_net_hub  = "999999999999"
        common_logging  = "999999999999"
        common_security = "999999999999"
        common_backup   = "999999999999"
        dev_net_spoke   = "999999999999"
        qa_net_spoke    = "999999999999"
        prod_net_spoke  = "999999999999"
      }
    }
  }
}

variables {
  org_id       = "123456789012"
  state_bucket = "banorte-bootstrap-seed-tfstate"
}

run "dos_key_rings_uno_por_region" {
  command = plan

  assert {
    condition     = { for r, kr in google_kms_key_ring.this : r => kr.name } == { "us-central1" = "banorte-common-sec-kr-uc1", "us-east4" = "banorte-common-sec-kr-ue4" }
    error_message = "Debe haber un key ring por región."
  }

  assert {
    condition     = alltrue([for r, kr in google_kms_key_ring.this : kr.location == r && kr.project == "banorte-common-lab"])
    error_message = "Los key rings deben estar en su región y en el proyecto de seguridad."
  }
}

run "llaves_por_servicio_y_region" {
  command = plan

  assert {
    condition     = length(google_kms_crypto_key.this) == 12
    error_message = "Deben existir seis llaves en cada una de las dos regiones."
  }

  assert {
    condition = toset([for k, v in google_kms_crypto_key.this : k]) == toset([
      for pair in setproduct(["us-central1", "us-east4"], ["sql", "storage", "filestore", "pd", "gke", "secrets"]) : "${pair[0]}/${pair[1]}"
    ])
    error_message = "Faltan llaves para Cloud SQL, Storage, Filestore, Persistent Disk, GKE o Secret Manager."
  }

  assert {
    condition     = google_kms_crypto_key.this["us-east4/sql"].name == "banorte-common-sec-sql"
    error_message = "Las llaves no siguen la convención de nombres."
  }
}

run "rotacion_y_etiquetas" {
  command = plan

  assert {
    condition     = alltrue([for k in google_kms_crypto_key.this : k.rotation_period == "7776000s" && k.purpose == "ENCRYPT_DECRYPT"])
    error_message = "Todas las llaves deben rotar cada 90 días."
  }

  assert {
    condition = alltrue([
      for k in google_kms_crypto_key.this : alltrue([
        for l in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(k.labels), l)
      ]) && k.labels["env"] == "common" && k.labels["managed_by"] == "terraform"
    ])
    error_message = "Faltan etiquetas obligatorias en las llaves."
  }

  assert {
    condition     = alltrue([for k in google_kms_crypto_key.this : k.version_template[0].protection_level == "SOFTWARE"])
    error_message = "El nivel de protección por defecto es SOFTWARE."
  }
}

run "agentes_de_servicio_en_las_llaves" {
  command = plan

  variables {
    key_members = {
      sql     = ["serviceAccount:service-111111111111@gcp-sa-cloud-sql.iam.gserviceaccount.com"]
      storage = ["serviceAccount:service-111111111111@gs-project-accounts.iam.gserviceaccount.com"]
    }
  }

  assert {
    condition     = length(google_kms_crypto_key_iam_member.users) == 4
    error_message = "Cada miembro debe recibir permiso en las llaves de las dos regiones."
  }

  assert {
    condition     = alltrue([for b in google_kms_crypto_key_iam_member.users : b.role == "roles/cloudkms.cryptoKeyEncrypterDecrypter"])
    error_message = "Solo se otorga cifrar y descifrar."
  }
}

run "secretos_base_sin_versiones" {
  command = plan

  assert {
    condition = jsonencode(module.secrets.secret_names) == jsonencode({
      "api-key"           = "banorte-common-sec-api-key"
      "db-password"       = "banorte-common-sec-db-password"
      "jwt-signing-key"   = "banorte-common-sec-jwt-signing-key"
      "tls-private-key"   = "banorte-common-sec-tls-private-key"
      "vpn-shared-secret" = "banorte-common-sec-vpn-shared-secret"
    })
    error_message = "Los secretos base no son los esperados."
  }

  assert {
    condition     = length(google_kms_crypto_key_iam_member.secretmanager) == 2
    error_message = "El agente de Secret Manager debe usar la llave de secretos en las dos regiones."
  }
}

run "sa_tf_workloads_lee_db_password" {
  command = plan

  assert {
    condition = toset([for b in local.secrets["db-password"].iam_members : b.role]) == toset(["roles/secretmanager.secretAccessor", "roles/secretmanager.viewer"]) && alltrue([
      for b in local.secrets["db-password"].iam_members : b.member == "serviceAccount:sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"
    ])
    error_message = "sa-tf-workloads debe tener secretAccessor y viewer sobre db-password (la etapa 5 lo lee con un recurso efímero)."
  }

  assert {
    condition     = length(local.secrets["api-key"].iam_members) == 0
    error_message = "Los demás secretos no se comparten con sa-tf-workloads."
  }
}

run "perimetro_de_prod_en_dry_run" {
  command = plan

  assert {
    condition     = module.perimeter_prod.mode == "dry_run" && module.perimeter_prod.perimeter_name == "banorte_prod_sec_perimeter"
    error_message = "El perímetro de prod debe estar en dry run."
  }

  assert {
    condition     = local.perimeter_resources == ["projects/999999999999"]
    error_message = "Sin proyectos de prod, el perímetro solo protege el proyecto de seguridad."
  }

  assert {
    condition     = google_access_context_manager_access_policy.this.parent == "organizations/123456789012"
    error_message = "La política de acceso debe crearse en la organización."
  }
}

run "reglas_de_entrada_de_terraform" {
  command = plan

  assert {
    condition     = length(local.perimeter_ingress_policies) == 1 && length(local.terraform_identities) == 5
    error_message = "Debe incluirse la regla de las cinco cuentas de Terraform."
  }

  assert {
    condition     = contains(local.terraform_identities, "serviceAccount:sa-tf-security@terraform-bnt.iam.gserviceaccount.com")
    error_message = "sa-tf-security debe poder usar las llaves y los secretos desde fuera del perímetro."
  }

  assert {
    condition     = toset([for o in local.perimeter_ingress_policies[0].to.operations : o.service_name]) == toset(["cloudkms.googleapis.com", "secretmanager.googleapis.com"])
    error_message = "La regla debe cubrir KMS y Secret Manager."
  }
}

run "proyectos_de_prod_como_variable" {
  command = plan

  variables {
    prod_project_numbers = ["111111111111", "222222222222"]
  }

  assert {
    condition     = local.perimeter_resources == ["projects/999999999999", "projects/111111111111", "projects/222222222222"]
    error_message = "Los proyectos de prod deben agregarse al perímetro."
  }
}

run "enforce_del_perimetro" {
  command = plan

  variables {
    enforce_perimeter = true
  }

  assert {
    condition     = module.perimeter_prod.mode == "enforced"
    error_message = "enforce_perimeter = true debe aplicar el perímetro."
  }
}

run "boveda_de_respaldos" {
  command = plan

  assert {
    condition     = module.backup_dr.backup_vault_name == "banorte-common-bkp-vault"
    error_message = "La bóveda no sigue la convención de nombres."
  }
}

run "rechaza_rotacion_mayor_a_90_dias" {
  command = plan

  variables {
    rotation_period = "8000000s"
  }

  expect_failures = [var.rotation_period]
}

run "rechaza_servicio_desconocido_en_key_members" {
  command = plan

  variables {
    key_members = { bigquery = ["serviceAccount:a@b.iam.gserviceaccount.com"] }
  }

  expect_failures = [var.key_members]
}

run "rechaza_numero_de_proyecto_con_prefijo" {
  command = plan

  variables {
    prod_project_numbers = ["projects/111111111111"]
  }

  expect_failures = [var.prod_project_numbers]
}

run "rechaza_org_id_invalido" {
  command = plan

  variables {
    org_id = "organizations/123456789012"
  }

  expect_failures = [var.org_id]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone" }
  }

  expect_failures = [var.labels]
}

run "espera_tras_crear_el_agente_de_secret_manager" {
  command = plan

  assert {
    condition     = time_sleep.secretmanager_identity.create_duration == "90s"
    error_message = "Debe esperarse a que IAM vea el agente de servicio antes de darle permiso sobre las llaves."
  }
}

run "secreto_de_la_vpn_legible_por_sa_tf_networks" {
  command = plan

  assert {
    condition     = toset([for b in local.secrets["vpn-shared-secret"].iam_members : b.role]) == toset(["roles/secretmanager.secretAccessor", "roles/secretmanager.viewer"])
    error_message = "El secreto de la VPN necesita secretAccessor (versions.access) y viewer (versions.get): el recurso efímero consulta la versión antes de leerla."
  }

  assert {
    condition     = alltrue([for b in local.secrets["vpn-shared-secret"].iam_members : b.member == "serviceAccount:sa-tf-networks@terraform-bnt.iam.gserviceaccount.com"])
    error_message = "Solo sa-tf-networks (etapa 3) debe leer el secreto de la VPN."
  }
}

run "sin_secreto_de_la_vpn" {
  command = plan

  variables {
    create_vpn_secret = false
  }

  assert {
    condition     = !contains(keys(local.secrets), "vpn-shared-secret") && length(local.secrets) == 4
    error_message = "create_vpn_secret = false debe omitir el secreto de la VPN."
  }
}

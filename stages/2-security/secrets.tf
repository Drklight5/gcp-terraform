# El agente de servicio de Secret Manager debe existir y poder usar las llaves
# antes de crear secretos con CMEK.
resource "google_project_service_identity" "secretmanager" {
  provider = google-beta

  project = local.security_project_id
  service = "secretmanager.googleapis.com"
}

# IAM aún no ve la cuenta justo después de crear el agente: el primer apply
# falló con "Service account service-...@gcp-sa-secretmanager... does not exist".
resource "time_sleep" "secretmanager_identity" {
  create_duration = "90s"

  depends_on = [google_project_service_identity.secretmanager]
}

resource "google_kms_crypto_key_iam_member" "secretmanager" {
  for_each = local.regions

  crypto_key_id = google_kms_crypto_key.this["${each.key}/secrets"].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${google_project_service_identity.secretmanager.email}"

  depends_on = [time_sleep.secretmanager_identity]
}

locals {
  # Secreto de la VPN hacia el datacenter (etapa 3): solo el contenedor, el valor
  # se carga fuera de Terraform. sa-tf-networks puede leerlo: secretAccessor da
  # secretmanager.versions.access, pero el recurso efímero del proveedor primero
  # consulta la versión (versions.get), que solo trae viewer.
  vpn_secret = {
    for name in(var.create_vpn_secret ? ["vpn-shared-secret"] : []) : name => {
      iam_members = [
        for role in ["roles/secretmanager.secretAccessor", "roles/secretmanager.viewer"] : {
          role   = role
          member = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["networks"]}"
        }
      ]
    }
  }

  # La etapa 5 lee la contraseña de Cloud SQL con un recurso efímero (modules/cloud-sql):
  # igual que con la VPN, hacen falta secretAccessor y viewer. sa-tf-workloads la lee solo
  # en db-password. El valor se carga fuera de Terraform.
  workloads_db_password_members = [
    for role in ["roles/secretmanager.secretAccessor", "roles/secretmanager.viewer"] : {
      role   = role
      member = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["workloads"]}"
    }
  ]

  base_secrets = {
    for name, s in var.secrets : name => name == "db-password" ? {
      iam_members = concat(s.iam_members, local.workloads_db_password_members)
    } : s
  }

  secrets = merge(local.base_secrets, local.vpn_secret)
}

# Solo los contenedores: los valores se cargan fuera de Terraform.
module "secrets" {
  source = "../../modules/secrets"

  project_id  = local.security_project_id
  environment = "common"
  domain      = "sec"

  kms_key_ids = {
    for region in keys(local.regions) : region => google_kms_crypto_key.this["${region}/secrets"].id
  }

  secrets             = local.secrets
  deletion_protection = var.secrets_deletion_protection
  labels              = local.labels

  depends_on = [google_kms_crypto_key_iam_member.secretmanager]
}

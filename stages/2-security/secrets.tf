# El agente de servicio de Secret Manager debe existir y poder usar las llaves
# antes de crear secretos con CMEK.
resource "google_project_service_identity" "secretmanager" {
  provider = google-beta

  project = local.security_project_id
  service = "secretmanager.googleapis.com"
}

resource "google_kms_crypto_key_iam_member" "secretmanager" {
  for_each = local.regions

  crypto_key_id = google_kms_crypto_key.this["${each.key}/secrets"].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${google_project_service_identity.secretmanager.email}"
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

  secrets             = var.secrets
  deletion_protection = var.secrets_deletion_protection
  labels              = local.labels

  depends_on = [google_kms_crypto_key_iam_member.secretmanager]
}

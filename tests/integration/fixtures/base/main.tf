# Proyecto efímero con una llave KMS lista para el módulo bajo prueba. Se destruye por
# completo con el fixture (deletion_policy = DELETE).
module "project" {
  source = "../../../../modules/project-factory"

  environment         = "dev"
  domain              = "itest"
  project_id          = var.project_id
  enforce_name_prefix = false
  folder_id           = var.folder_id
  billing_account     = var.billing_account
  deletion_policy     = "DELETE"
  labels              = var.labels

  activate_apis = distinct(concat(
    ["cloudkms.googleapis.com", "storage.googleapis.com"],
    var.activate_apis,
  ))
}

# Agente de servicio de Cloud Storage: cifra con la llave.
data "google_storage_project_service_account" "gcs" {
  project    = module.project.project_id
  depends_on = [module.project]
}

resource "google_project_service_identity" "sql" {
  count    = var.enable_sql_agent ? 1 : 0
  provider = google-beta

  project = module.project.project_id
  service = "sqladmin.googleapis.com"

  depends_on = [module.project]
}

module "kms" {
  source = "../../../../modules/kms"

  project_id      = module.project.project_id
  environment     = "dev"
  domain          = "itest"
  location        = "us-central1"
  prevent_destroy = false
  labels          = var.labels

  encrypter_decrypter_members = concat(
    ["serviceAccount:${data.google_storage_project_service_account.gcs.email_address}"],
    [for a in google_project_service_identity.sql : "serviceAccount:${a.email}"],
  )

  depends_on = [module.project]
}

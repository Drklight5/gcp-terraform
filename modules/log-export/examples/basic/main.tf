provider "google" {
  project = "banorte-dev-log-prj"
  region  = "us-central1"
}

module "log_export" {
  source = "../.."

  org_id             = "000000000000"
  logging_project_id = "banorte-dev-log-prj"
  environment        = "dev"
  domain             = "log"
  location           = "us-central1"
  retention_days     = 30

  # false para poder destruir en pruebas. Bloquear un bucket es irreversible.
  locked = false
}

output "bucket_name" {
  value = module.log_export.bucket_name
}

output "writer_identity" {
  value = module.log_export.writer_identity
}

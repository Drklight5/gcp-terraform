provider "google" {
  project = "banorte-dev-bkp-prj"
  region  = "us-central1"
}

module "backup_dr" {
  source = "../.."

  project_id             = "banorte-dev-bkp-prj"
  environment            = "dev"
  domain                 = "bkp"
  location               = "us-central1"
  minimum_retention_days = 7
  kms_key_id             = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-backup"

  # DELETE solo en pruebas; el valor por defecto es PREVENT.
  deletion_policy = "DELETE"

  labels = {
    env         = "dev"
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "backup_vault_id" {
  value = module.backup_dr.backup_vault_id
}

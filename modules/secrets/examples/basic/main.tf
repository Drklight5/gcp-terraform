provider "google" {
  project = "banorte-dev-sec-prj"
  region  = "us-central1"
}

module "secrets" {
  source = "../.."

  project_id  = "banorte-dev-sec-prj"
  environment = "dev"
  domain      = "sec"

  # Una llave por región de réplica, en la misma región.
  kms_key_ids = {
    "us-central1" = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr-uc1/cryptoKeys/banorte-dev-sec-secrets"
    "us-east4"    = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/banorte-dev-sec-kr-ue4/cryptoKeys/banorte-dev-sec-secrets"
  }

  secrets = {
    "db-password" = {
      iam_members = [
        { role = "roles/secretmanager.secretAccessor", member = "serviceAccount:app@banorte-dev-sec-prj.iam.gserviceaccount.com" },
        { role = "roles/secretmanager.secretVersionAdder", member = "group:grp-security-admins@example.com" },
      ]
    }
    "api-token" = {}
  }

  # false para poder destruir en pruebas.
  deletion_protection = false

  labels = {
    env         = "dev"
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "secret_ids" {
  value = module.secrets.secret_ids
}

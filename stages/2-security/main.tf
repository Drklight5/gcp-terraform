# Salidas de 0-bootstrap (proyecto semilla y cuentas de servicio) y de 1-org (proyectos).
data "terraform_remote_state" "bootstrap" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

# El proyecto semilla es el proyecto de cuota y de facturación de las APIs.
provider "google" {
  region                = var.primary_region
  user_project_override = true
  billing_project       = data.terraform_remote_state.bootstrap.outputs.seed_project_id
}

provider "google-beta" {
  region                = var.primary_region
  user_project_override = true
  billing_project       = data.terraform_remote_state.bootstrap.outputs.seed_project_id
}

locals {
  parent = "organizations/${var.org_id}"

  # Con project_layout = single de 1-org, todas las claves apuntan al mismo proyecto.
  security_project_id     = data.terraform_remote_state.org.outputs.project_ids["common_security"]
  security_project_number = data.terraform_remote_state.org.outputs.project_numbers["common_security"]
  backup_project_id       = data.terraform_remote_state.org.outputs.project_ids["common_backup"]

  labels = merge(var.labels, {
    env        = "common"
    managed_by = "terraform"
  })

  # Un key ring por región (primaria y DR) con sus abreviaturas.
  regions = {
    "us-central1" = "uc1"
    "us-east4"    = "ue4"
  }

  # Llaves por servicio: Cloud SQL, Storage, Filestore, Persistent Disk, GKE y
  # Secret Manager (los secretos usan CMEK).
  key_names = ["sql", "storage", "filestore", "pd", "gke", "secrets"]

  keys = {
    for pair in setproduct(keys(local.regions), local.key_names) :
    "${pair[0]}/${pair[1]}" => { region = pair[0], name = pair[1] }
  }
}

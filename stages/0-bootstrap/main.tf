provider "google" {
  region                = var.region
  user_project_override = true
  billing_project       = var.seed_project_id
}

provider "google-beta" {
  region                = var.region
  user_project_override = true
  billing_project       = var.seed_project_id
}

locals {
  labels = {
    env         = "bootstrap"
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

# Carpeta y proyecto semilla creados a mano: se importan.
import {
  to = google_folder.bootstrap
  id = "folders/${var.bootstrap_folder_id}"
}

import {
  to = module.seed_project.google_project.this
  id = var.seed_project_id
}

resource "google_folder" "bootstrap" {
  display_name        = "bootstrap"
  parent              = "organizations/${var.org_id}"
  deletion_protection = true
}

module "seed_project" {
  source = "../../modules/project-factory"

  environment     = "bootstrap"
  domain          = "seed"
  project_id      = var.seed_project_id
  project_name    = var.seed_project_name
  folder_id       = google_folder.bootstrap.folder_id
  billing_account = var.billing_account
  labels          = local.labels

  # Proyecto existente: el ID no sigue la convención; el nombre visible sí.
  enforce_name_prefix = false

  # APIs de las etapas 0 a 5: al ser el proyecto de cuota, deben estar
  # habilitadas aquí. Detalle por etapa en README.md.
  activate_apis = [
    "accesscontextmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "backupdr.googleapis.com",
    "billingbudgets.googleapis.com",
    "certificatemanager.googleapis.com",
    "cloudasset.googleapis.com",
    "cloudbilling.googleapis.com",
    "cloudkms.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "compute.googleapis.com",
    "container.googleapis.com",
    "dns.googleapis.com",
    "file.googleapis.com",
    "gkebackup.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "ids.googleapis.com",
    "logging.googleapis.com",
    "memorystore.googleapis.com",
    "monitoring.googleapis.com",
    "networkconnectivity.googleapis.com",
    "networkmanagement.googleapis.com",
    "networksecurity.googleapis.com",
    "networkservices.googleapis.com",
    "orgpolicy.googleapis.com",
    "redis.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "securitycenter.googleapis.com",
    "servicenetworking.googleapis.com",
    "serviceusage.googleapis.com",
    "sqladmin.googleapis.com",
    "storage.googleapis.com",
    "sts.googleapis.com",
    "vpcaccess.googleapis.com",
  ]
}

# Auditoría completa: el proyecto guarda estado y cuentas de Terraform.
resource "google_project_iam_audit_config" "seed" {
  project = module.seed_project.project_id
  service = "allServices"

  audit_log_config {
    log_type = "ADMIN_READ"
  }

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }

  # Requiere las APIs habilitadas.
  depends_on = [module.seed_project]
}

module "kms" {
  source = "../../modules/kms"

  project_id  = module.seed_project.project_id
  environment = "bootstrap"
  domain      = "seed"
  location    = var.region
  key_name    = "tfstate"
  labels      = local.labels

  depends_on = [module.seed_project]
}

# Agente de servicio de GCS; email desconocido hasta crear el proyecto.
# Sin depends_on sobre el módulo: al cambiar sus APIs, la lectura se aplazaría
# al apply y Terraform reemplazaría el permiso del agente sobre la llave.
data "google_storage_project_service_account" "gcs" {
  project = module.seed_project.project_id
}

resource "google_kms_crypto_key_iam_member" "gcs_agent" {
  crypto_key_id = module.kms.crypto_key_id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${data.google_storage_project_service_account.gcs.email_address}"
}

module "state_bucket" {
  source = "../../modules/storage"

  project_id  = module.seed_project.project_id
  environment = "bootstrap"
  domain      = "seed"
  name_suffix = "tfstate"
  location    = var.region
  kms_key_id  = module.kms.crypto_key_id
  labels      = local.labels

  lifecycle_rules = [
    {
      action    = { type = "Delete" }
      condition = { num_newer_versions = 20, with_state = "ARCHIVED" }
    },
  ]

  # CMEK requiere el permiso previo del agente.
  depends_on = [google_kms_crypto_key_iam_member.gcs_agent]
}

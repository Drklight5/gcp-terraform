# El proyecto semilla es el proyecto de cuota y de facturación de las APIs.
provider "google" {
  region                = var.primary_region
  user_project_override = true
  billing_project       = local.seed_project_id
}

provider "google-beta" {
  region                = var.primary_region
  user_project_override = true
  billing_project       = local.seed_project_id
}

locals {
  project_suffix = var.project_id_suffix == "" ? "" : "-${var.project_id_suffix}"

  # APIs de las cargas de la etapa 5. compute.googleapis.com también la agrega
  # project-factory al adjuntar el proyecto a Shared VPC.
  app_apis = [
    "artifactregistry.googleapis.com",
    "backupdr.googleapis.com",
    "binaryauthorization.googleapis.com",
    "compute.googleapis.com",
    "container.googleapis.com",
    "file.googleapis.com",
    "gkebackup.googleapis.com",
    "iam.googleapis.com", # Cuentas de servicio de las apps.
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "redis.googleapis.com",
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "storage.googleapis.com",
  ]

  # single: un proyecto de servicio en la carpeta common, adjunto a banorte-common-lab.
  # full: uno por entorno en su carpeta, adjunto a su net-spoke.
  apps = local.project_layout == "single" ? tomap({
    common = {
      env        = "common"
      project_id = "banorte-common-lab-app${local.project_suffix}"
      folder_id  = local.folder_ids["common"]
      host       = local.host_project_ids["dev"]
    }
    }) : tomap({
    for e in ["dev", "qa", "prod"] : e => {
      env        = e
      project_id = "banorte-${e}-app-core${local.project_suffix}"
      folder_id  = local.folder_ids[e]
      host       = local.host_project_ids[e]
    }
  })

  # El módulo agrega managed_by = terraform y fuerza env con el entorno.
  app_labels = { for k, app in local.apps : k => merge(var.labels, { env = app.env }) }

  # Entorno -> proyecto de servicio. En single, los tres entornos usan el mismo.
  env_to_app = { for e in ["dev", "qa", "prod"] : e => local.project_layout == "single" ? "common" : e }
}

# Proyecto de servicio. Con shared_vpc_host_project_id, project-factory crea
# google_compute_shared_vpc_service_project (requiere compute.xpnAdmin en sa-tf-projects).
module "app" {
  source   = "../../modules/project-factory"
  for_each = local.apps

  environment                = each.value.env
  domain                     = "app"
  project_id                 = each.value.project_id
  folder_id                  = each.value.folder_id
  billing_account            = var.billing_account
  activate_apis              = local.app_apis
  shared_vpc_host_project_id = each.value.host
  deletion_policy            = var.deletion_policy

  enable_budget   = var.enable_budget
  budget_amount   = var.budget_amount
  budget_currency = var.budget_currency

  labels = local.app_labels[each.key]
}

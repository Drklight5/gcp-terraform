# Salidas de 0-bootstrap (proyecto semilla, cuentas de servicio).
data "terraform_remote_state" "bootstrap" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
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

  # Sufijo opcional por si un ID banorte-* ya está tomado (los IDs son globales).
  project_suffix = var.project_id_suffix == "" ? "" : "-${var.project_id_suffix}"

  common_apis = ["logging.googleapis.com", "monitoring.googleapis.com"]

  spoke_apis = concat(local.common_apis, [
    "compute.googleapis.com",
    "dns.googleapis.com",
    "networkconnectivity.googleapis.com",
    "servicenetworking.googleapis.com",
  ])

  # GKE en Shared VPC exige container.googleapis.com también en el proyecto host.
  host_apis = concat(local.spoke_apis, ["container.googleapis.com"])

  # Disposición completa (7 proyectos). ID: banorte-<env>-<slug>; los tres net-spoke
  # los usa la etapa 3.
  full_projects = {
    common_net_hub = {
      env    = "common"
      domain = "net"
      slug   = "net-hub"
      folder = "common"
      apis = concat(local.spoke_apis, [
        "networkmanagement.googleapis.com",
        "networksecurity.googleapis.com",
        "ids.googleapis.com",
      ])
    }
    common_logging = {
      env    = "common"
      domain = "logging"
      slug   = "logging"
      folder = "common"
      # Pub/Sub y Cloud Asset: temas del feed de cambios y de las notificaciones de SCC.
      apis = concat(local.common_apis, ["pubsub.googleapis.com", "cloudasset.googleapis.com"])
    }
    common_security = {
      env    = "common"
      domain = "security"
      slug   = "security"
      folder = "common"
      apis = concat(local.common_apis, [
        "cloudkms.googleapis.com",
        "secretmanager.googleapis.com",
        "securitycenter.googleapis.com",
      ])
    }
    common_backup = {
      env    = "common"
      domain = "backup"
      slug   = "backup"
      folder = "common"
      apis = concat(local.common_apis, [
        "backupdr.googleapis.com",
        "storage.googleapis.com",
        "cloudkms.googleapis.com",
      ])
    }
    dev_net_spoke = {
      env    = "dev"
      domain = "net"
      slug   = "net-spoke"
      folder = "dev"
      apis   = local.host_apis
    }
    qa_net_spoke = {
      env    = "qa"
      domain = "net"
      slug   = "net-spoke"
      folder = "qa"
      apis   = local.host_apis
    }
    prod_net_spoke = {
      env    = "prod"
      domain = "net"
      slug   = "net-spoke"
      folder = "prod"
      apis   = local.host_apis
    }
  }

  # Laboratorio: un solo proyecto con las APIs de todos (la cuenta de facturación
  # limita los proyectos vinculados). Sin aislamiento entre entornos; es el host de
  # Shared VPC y el proyecto de servicio lo crea 4-projects.
  single_project = {
    common_lab = {
      env    = "common"
      domain = "lab"
      slug   = "lab"
      folder = "common"
      apis   = distinct(flatten([for p in local.full_projects : p.apis]))
    }
  }

  projects = var.project_layout == "single" ? tomap(local.single_project) : tomap(local.full_projects)

  # Proyecto lógico -> proyecto que lo aloja. Las salidas conservan las siete claves.
  project_key = {
    for k in keys(local.full_projects) : k => var.project_layout == "single" ? "common_lab" : k
  }

  # Proyectos host de Shared VPC: banorte-common-lab (single) o los tres net-spoke (full).
  host_project_keys = toset([for k in ["dev_net_spoke", "qa_net_spoke", "prod_net_spoke"] : local.project_key[k]])
}

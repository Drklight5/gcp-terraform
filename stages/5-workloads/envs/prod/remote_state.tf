# Único punto de lectura de otras etapas, traducido a locals: el resto de la raíz solo
# usa local.*.
data "terraform_remote_state" "projects" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "4-projects"
  }
}

data "terraform_remote_state" "networks" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "3-networks/${var.environment}"
  }

  # Mientras 3-networks/<entorno> no se haya aplicado, el estado está vacío y las salidas no
  # existen: estos valores dejan que el plan (pr-plan) se evalúe. Aplicar con ellos falla en la
  # API: primero hay que aplicar la etapa 3 del entorno.
  defaults = {
    network_id = "projects/pendiente/global/networks/pendiente-aplicar-3-networks"
    subnets = {
      app = {
        id     = "projects/pendiente/regions/us-central1/subnetworks/pendiente-aplicar-3-networks-app"
        name   = "pendiente-aplicar-3-networks-app"
        region = "us-central1"
        cidr   = "10.255.0.0/24"
      }
      gke = {
        id     = "projects/pendiente/regions/us-central1/subnetworks/pendiente-aplicar-3-networks-gke"
        name   = "pendiente-aplicar-3-networks-gke"
        region = "us-central1"
        cidr   = "10.255.1.0/24"
      }
      dr = {
        id     = "projects/pendiente/regions/us-east4/subnetworks/pendiente-aplicar-3-networks-dr"
        name   = "pendiente-aplicar-3-networks-dr"
        region = "us-east4"
        cidr   = "10.255.128.0/24"
      }
    }
    gke_secondary_ranges = {
      pods     = "gke-pods"
      services = "gke-services"
    }
    dr_gke_secondary_ranges = {
      pods     = "dr-gke-pods"
      services = "dr-gke-services"
    }
  }
}

data "terraform_remote_state" "security" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

locals {
  # 4-projects: con project_layout = single los tres entornos usan banorte-common-lab-app.
  project_id = data.terraform_remote_state.projects.outputs.app_project_ids[var.environment]

  # 3-networks/<entorno>. La red y las subredes viven en el proyecto host de Shared VPC.
  network_id         = data.terraform_remote_state.networks.outputs.network_id
  app_subnet_id      = data.terraform_remote_state.networks.outputs.subnets["app"].id
  app_subnet_cidr    = data.terraform_remote_state.networks.outputs.subnets["app"].cidr
  gke_subnet_id      = data.terraform_remote_state.networks.outputs.subnets["gke"].id
  gke_pods_range     = data.terraform_remote_state.networks.outputs.gke_secondary_ranges["pods"]
  gke_services_range = data.terraform_remote_state.networks.outputs.gke_secondary_ranges["services"]
  # Subred DR y sus rangos para el clúster GKE de respaldo; null hasta que 3-networks/prod los cree.
  dr_subnet_id          = try(data.terraform_remote_state.networks.outputs.subnets["dr"].id, null)
  dr_subnet_cidr        = try(data.terraform_remote_state.networks.outputs.subnets["dr"].cidr, null)
  dr_gke_pods_range     = try(data.terraform_remote_state.networks.outputs.dr_gke_secondary_ranges["pods"], null)
  dr_gke_services_range = try(data.terraform_remote_state.networks.outputs.dr_gke_secondary_ranges["services"], null)
  managed_range_name    = "banorte-${var.environment}-net-managed-range" # La crea network-spoke con la conexión de servicios privados.
  kms_keys_primary      = data.terraform_remote_state.security.outputs.kms_key_ids[var.primary_region]
  kms_keys_dr           = data.terraform_remote_state.security.outputs.kms_key_ids[var.dr_region]
  backup_vault_id       = try(data.terraform_remote_state.security.outputs.backup_vault_id, null)
  db_password_secret    = data.terraform_remote_state.security.outputs.secret_ids["db-password"]
}

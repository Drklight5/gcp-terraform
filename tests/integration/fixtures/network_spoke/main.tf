locals {
  labels = {
    env         = "dev"
    app         = "itest"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

provider "google" {}
provider "google-beta" {}

module "base" {
  source = "../base"

  project_id      = var.project_id
  folder_id       = var.folder_id
  billing_account = var.billing_account
  activate_apis   = ["compute.googleapis.com", "servicenetworking.googleapis.com"]
  labels          = local.labels
}

# Hub mínimo para el modo peering: evita depender de NCC y del hub real.
resource "google_compute_network" "hub" {
  project                 = module.base.project_id
  name                    = "banorte-dev-itest-hub"
  auto_create_subnetworks = false
}

module "spoke" {
  source = "../../../../modules/network-spoke"

  project_id            = module.base.project_id
  environment           = "dev"
  connectivity_mode     = "peering"
  hub_network_self_link = google_compute_network.hub.self_link
  labels                = local.labels

  subnet_cidrs = {
    primary          = "10.200.0.0/24"
    gke_nodes        = "10.200.1.0/24"
    gke_pods         = "10.201.0.0/20"
    gke_services     = "10.202.0.0/24"
    managed_services = "10.203.0.0/24"
  }

  depends_on = [module.base]
}

output "project_id" {
  value = module.base.project_id
}

output "network_self_link" {
  value = module.spoke.network_self_link
}

output "network_name" {
  value = google_compute_network.hub.name
}

output "app_subnet_name" {
  value = module.spoke.subnets["app"].name
}

output "gke_subnet_name" {
  value = module.spoke.subnets["gke"].name
}

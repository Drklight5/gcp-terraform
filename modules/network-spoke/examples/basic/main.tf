provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "network_spoke" {
  source = "../.."

  project_id  = "banorte-common-lab"
  environment = "dev"

  subnet_cidrs = {
    primary          = "10.10.0.0/20"
    gke_nodes        = "10.10.16.0/20"
    gke_pods         = "10.10.64.0/18"
    gke_services     = "10.10.32.0/20"
    managed_services = "10.10.240.0/20"
  }

  hub_ncc_hub_id = "projects/banorte-common-lab/locations/global/hubs/banorte-hub-ncc-hub"

  labels = {
    env         = "dev"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
}

output "network_self_link" {
  value = module.network_spoke.network_self_link
}

output "subnets" {
  value = module.network_spoke.subnets
}

output "gke_secondary_ranges" {
  value = module.network_spoke.gke_secondary_ranges
}

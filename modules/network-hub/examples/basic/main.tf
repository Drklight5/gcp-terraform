provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "network_hub" {
  source = "../.."

  project_id       = "banorte-common-lab"
  hub_cidr_primary = "10.0.0.0/24"
  hub_cidr_dr      = "10.0.1.0/24"

  labels = {
    env         = "hub"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
}

output "network_self_link" {
  value = module.network_hub.network_self_link
}

output "ncc_hub_id" {
  value = module.network_hub.ncc_hub_id
}

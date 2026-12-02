provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "dns" {
  source = "../.."

  project_id     = "banorte-common-lab"
  hub_network_id = "projects/banorte-common-lab/global/networks/banorte-hub-net-vpc"

  env_network_ids = {
    dev  = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
    qa   = "projects/banorte-common-lab/global/networks/banorte-qa-net-vpc"
    prod = "projects/banorte-common-lab/global/networks/banorte-prod-net-vpc"
  }

  onprem_dns_ip = "192.168.0.10"

  labels = {
    env         = "hub"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
}

output "forwarding_zone_name" {
  value = module.dns.forwarding_zone_name
}

output "peering_zone_names" {
  value = module.dns.peering_zone_names
}

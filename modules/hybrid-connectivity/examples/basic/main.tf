provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "hybrid_connectivity" {
  source = "../.."

  project_id = "banorte-common-lab"
  network    = "projects/banorte-common-lab/global/networks/banorte-hub-net-vpc"
  router_id  = "projects/banorte-common-lab/regions/us-central1/routers/banorte-hub-net-router-us-central1"

  # Rangos de GCP que se anuncian al datacenter (hub y spokes).
  gcp_ranges = ["10.0.0.0/24", "10.10.0.0/16", "10.20.0.0/16", "10.30.0.0/16"]

  peer_asn          = 64513
  peer_external_ips = ["203.0.113.10", "203.0.113.11"]

  shared_secret_id      = "projects/banorte-common-lab/secrets/banorte-common-sec-vpn-shared-secret"
  shared_secret_version = 1

  connectivity_mode = "ncc"
  ncc_hub_id        = "projects/banorte-common-lab/locations/global/hubs/banorte-hub-ncc-hub"

  labels = {
    env         = "hub"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
}

output "gateway_ip_addresses" {
  value = module.hybrid_connectivity.gateway_ip_addresses
}

output "ncc_spoke_group" {
  value = module.hybrid_connectivity.ncc_spoke_group
}

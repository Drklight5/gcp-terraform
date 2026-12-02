provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "cloud_ids" {
  source = "../.."

  enable_cloud_ids = true
  project_id       = "banorte-common-lab"
  environment      = "prod"
  network_id       = "projects/banorte-common-lab/global/networks/banorte-prod-net-vpc"

  mirrored_subnetworks = [
    "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-prod-net-app-primary",
  ]
}

output "packet_mirroring_id" {
  value = module.cloud_ids.packet_mirroring_id
}

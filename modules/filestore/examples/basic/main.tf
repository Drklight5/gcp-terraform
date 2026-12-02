provider "google" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

module "filestore" {
  source = "../.."

  # Cobra por 1 TiB aunque no se use: actívalo solo cuando haga falta.
  enable_filestore = true

  project_id  = "banorte-dev-data-prj"
  environment = "dev"
  domain      = "data"
  zone        = "us-central1-a"

  tier        = "BASIC_HDD"
  capacity_gb = 1024

  network_id          = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  reserved_ip_range   = "banorte-dev-net-managed-range"
  kms_key_id          = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-nfs"
  deletion_protection = false

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "nfs_ip_addresses" {
  value = module.filestore.ip_addresses
}

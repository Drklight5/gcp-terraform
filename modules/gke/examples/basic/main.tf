provider "google" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

module "gke" {
  source = "../.."

  project_id  = "banorte-common-lab-app"
  environment = "dev"
  domain      = "app"

  network_id    = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-gke"

  master_ipv4_cidr_block = "172.16.0.0/28"

  database_encryption_kms_key_id = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-ring/cryptoKeys/gke"
  boot_disk_kms_key_id           = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-ring/cryptoKeys/pd"
  service_account_email          = "banorte-dev-gke-nodes@banorte-common-lab-app.iam.gserviceaccount.com"

  deletion_protection = false

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "cluster_name" {
  value = module.gke.cluster_name
}

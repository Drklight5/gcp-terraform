provider "google" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

module "compute_mig" {
  source = "../.."

  project_id  = "banorte-common-lab-app"
  environment = "dev"
  domain      = "app"

  subnetwork_id         = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  disk_kms_key_id       = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-ring/cryptoKeys/pd"
  service_account_email = "banorte-dev-mig@banorte-common-lab-app.iam.gserviceaccount.com"
  network_tags          = ["app-mig"]

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "instance_group" {
  value = module.compute_mig.instance_group
}

provider "google" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

module "cloud_run" {
  source = "../.."

  project_id  = "banorte-common-lab-app"
  environment = "dev"
  domain      = "app"

  image = "us-docker.pkg.dev/cloudrun/container/hello:latest"

  service_account_email = "banorte-dev-run@banorte-common-lab-app.iam.gserviceaccount.com"
  kms_key_id            = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-ring/cryptoKeys/storage"

  network_id    = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"

  deletion_protection = false

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "neg_id" {
  value = module.cloud_run.neg_id
}

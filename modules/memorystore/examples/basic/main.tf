provider "google" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

module "memorystore" {
  source = "../.."

  project_id  = "banorte-dev-data-prj"
  environment = "dev"
  domain      = "data"
  region      = "us-central1"
  zone        = "us-central1-a"

  network_id        = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  reserved_ip_range = "banorte-dev-net-managed-range"
  kms_key_id        = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-redis"

  tier                = "BASIC"
  memory_size_gb      = 1
  deletion_protection = false

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "redis_host" {
  value = module.memorystore.host
}

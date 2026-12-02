provider "google" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-dev-data-prj"
  region  = "us-central1"
}

module "cloud_sql" {
  source = "../.."

  project_id  = "banorte-dev-data-prj"
  environment = "dev"
  domain      = "data"
  region      = "us-central1"

  network_id         = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  allocated_ip_range = "banorte-dev-net-managed-range"
  kms_key_id         = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-sql"

  availability_type   = "ZONAL"
  sql_tier            = "db-g1-small"
  deletion_protection = false

  enable_dr_replica = false

  app_password_secret_id = "projects/banorte-dev-sec-kms/secrets/banorte-dev-sec-sql-app-password"
  app_password_version   = 1

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "connection_name" {
  value = module.cloud_sql.connection_name
}

output "private_ip_address" {
  value = module.cloud_sql.private_ip_address
}

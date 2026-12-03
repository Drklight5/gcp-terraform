locals {
  labels = {
    env         = "dev"
    app         = "itest"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

provider "google" {}
provider "google-beta" {}

module "base" {
  source = "../base"

  project_id       = var.project_id
  folder_id        = var.folder_id
  billing_account  = var.billing_account
  enable_sql_agent = true
  labels           = local.labels
  activate_apis = [
    "compute.googleapis.com",
    "servicenetworking.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
  ]
}

# La conexión de servicios privados la crea network-spoke; el hub solo da el peering.
resource "google_compute_network" "hub" {
  project                 = module.base.project_id
  name                    = "banorte-dev-itest-hub"
  auto_create_subnetworks = false
}

module "spoke" {
  source = "../../../../modules/network-spoke"

  project_id            = module.base.project_id
  environment           = "dev"
  connectivity_mode     = "peering"
  hub_network_self_link = google_compute_network.hub.self_link
  labels                = local.labels

  subnet_cidrs = {
    primary          = "10.210.0.0/24"
    gke_nodes        = "10.210.1.0/24"
    gke_pods         = "10.211.0.0/20"
    gke_services     = "10.212.0.0/24"
    managed_services = "10.213.0.0/24"
  }
}

# Contraseña de la aplicación: solo existe mientras dura la prueba.
resource "random_password" "app" {
  length  = 24
  special = false
}

resource "google_secret_manager_secret" "app" {
  project   = module.base.project_id
  secret_id = "banorte-dev-itest-sql-app-password"

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "app" {
  secret      = google_secret_manager_secret.app.id
  secret_data = random_password.app.result
}

module "cloud_sql" {
  source = "../../../../modules/cloud-sql"

  project_id  = module.base.project_id
  environment = "dev"
  domain      = "itest"
  region      = "us-central1"

  network_id         = module.spoke.network_id
  allocated_ip_range = "banorte-dev-net-managed-range"
  kms_key_id         = module.base.kms_key_id

  availability_type   = "ZONAL"
  sql_tier            = "db-g1-small"
  deletion_protection = false
  enable_dr_replica   = false

  app_password_secret_id = google_secret_manager_secret.app.name
  app_password_version   = 1
  labels                 = local.labels

  depends_on = [google_secret_manager_secret_version.app]
}

output "project_id" {
  value = module.base.project_id
}

output "instance_name" {
  value = module.cloud_sql.instance_name
}

output "connection_name" {
  value = module.cloud_sql.connection_name
}

output "private_ip_address" {
  value = module.cloud_sql.private_ip_address
}

output "database_name" {
  value = module.cloud_sql.database_name
}

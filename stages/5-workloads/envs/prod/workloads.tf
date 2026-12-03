# ---------------------------------------------------------------------------
# Cómputo: GKE, MIG y Cloud Run. Todo privado, con CMEK y en las subredes del host.
# ---------------------------------------------------------------------------
locals {
  gke_node_pool = values(var.gke_node_pools)[0]
}

module "gke" {
  count  = var.enable_gke ? 1 : 0
  source = "../../../../modules/gke"

  project_id  = local.project_id
  environment = var.environment
  region      = var.primary_region
  regional    = var.gke_regional
  zone        = var.gke_zone

  network_id          = local.network_id
  subnetwork_id       = local.gke_subnet_id
  pods_range_name     = local.gke_pods_range
  services_range_name = local.gke_services_range

  master_ipv4_cidr_block = var.gke_master_cidr
  master_authorized_networks = concat(
    [{ cidr_block = local.app_subnet_cidr, display_name = "subred-app" }],
    var.gke_master_authorized_networks,
  )

  database_encryption_kms_key_id = local.kms_key_ids["gke"]
  boot_disk_kms_key_id           = local.kms_key_ids["pd"]
  service_account_email          = google_service_account.app["gke"].email

  machine_type   = local.gke_node_pool.machine_type
  disk_size_gb   = local.gke_node_pool.disk_size_gb
  node_count     = local.gke_node_pool.node_count
  min_node_count = local.gke_node_pool.min_node_count
  max_node_count = local.gke_node_pool.max_node_count

  deletion_protection = var.deletion_protection
  enable_backup_plan  = var.enable_gke_backup_plan
  backup_kms_key_id   = var.enable_gke_backup_plan ? local.kms_key_ids["gke"] : null
  backup_retain_days  = var.gke_backup_retain_days

  labels = local.labels

  # La política de Binary Authorization y los roles de la cuenta de los nodos van antes.
  depends_on = [google_binary_authorization_policy.this, google_project_iam_member.app]
}

module "mig" {
  count  = var.enable_mig ? 1 : 0
  source = "../../../../modules/compute-mig"

  project_id  = local.project_id
  environment = var.environment
  region      = var.primary_region

  subnetwork_id         = local.app_subnet_id
  service_account_email = google_service_account.app["mig"].email
  disk_kms_key_id       = local.kms_key_ids["pd"]

  machine_type   = var.mig_machine_type
  min_replicas   = var.mig_min_replicas
  max_replicas   = var.mig_max_replicas
  startup_script = var.mig_startup_script

  labels = local.labels

  depends_on = [google_project_iam_member.app]
}

module "cloud_run" {
  count  = var.enable_cloud_run ? 1 : 0
  source = "../../../../modules/cloud-run"

  project_id  = local.project_id
  environment = var.environment
  region      = var.primary_region

  image                 = var.cloud_run_image
  service_account_email = google_service_account.app["run"].email
  kms_key_id            = local.kms_key_ids["run"]
  network_id            = local.network_id
  subnetwork_id         = local.app_subnet_id

  min_instances       = var.cloud_run_min_instances
  max_instances       = var.cloud_run_max_instances
  deletion_protection = var.deletion_protection

  labels = local.labels

  depends_on = [google_project_iam_member.app]
}

# El balanceador entra a Cloud Run con el ingreso INTERNAL_LOAD_BALANCER: la identidad
# del invocador es allUsers y la protección es Cloud Armor en el balanceador. Con
# cloud_run_allow_public_invoker = false solo invocan las cuentas que se autoricen aparte.
resource "google_cloud_run_v2_service_iam_member" "invoker" {
  count = var.enable_cloud_run && var.cloud_run_allow_public_invoker ? 1 : 0

  project  = local.project_id
  location = var.primary_region
  name     = module.cloud_run[0].service_name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# ---------------------------------------------------------------------------
# Datos: Cloud SQL, Memorystore, Storage y Filestore. Red privada y CMEK.
# ---------------------------------------------------------------------------
module "cloud_sql" {
  count  = var.enable_cloud_sql ? 1 : 0
  source = "../../../../modules/cloud-sql"

  project_id  = local.project_id
  environment = var.environment
  domain      = "app"
  region      = var.primary_region

  network_id         = local.network_id
  allocated_ip_range = local.managed_range_name
  kms_key_id         = local.kms_key_ids["sql"]

  database_version  = var.sql_database_version
  sql_tier          = var.sql_tier
  availability_type = var.sql_availability_type
  disk_size_gb      = var.sql_disk_size_gb
  ssl_mode          = var.sql_ssl_mode

  enable_dr_replica = var.enable_sql_dr_replica
  dr_region         = var.dr_region
  dr_kms_key_id     = var.enable_sql_dr_replica ? local.kms_keys_dr["sql"] : null

  # La contraseña se lee de Secret Manager como recurso efímero durante el apply.
  app_password_secret_id = local.db_password_secret

  deletion_protection = var.deletion_protection

  labels = local.labels
}

module "memorystore" {
  count  = var.enable_memorystore ? 1 : 0
  source = "../../../../modules/memorystore"

  project_id  = local.project_id
  environment = var.environment
  domain      = "app"
  region      = var.primary_region

  network_id        = local.network_id
  reserved_ip_range = local.managed_range_name
  kms_key_id        = local.kms_key_ids["redis"]

  tier           = var.memorystore_tier
  memory_size_gb = var.memorystore_memory_size_gb

  deletion_protection = var.deletion_protection

  labels = local.labels
}

module "storage" {
  count  = var.enable_storage ? 1 : 0
  source = "../../../../modules/storage"

  project_id  = local.project_id
  environment = var.environment
  domain      = "app"
  name_suffix = var.storage_name_suffix
  location    = var.primary_region
  kms_key_id  = local.kms_key_ids["storage"]

  # Con deletion_protection = false (dev) el bucket se puede borrar aunque tenga objetos.
  force_destroy = !var.deletion_protection

  labels = local.labels
}

module "filestore" {
  source = "../../../../modules/filestore"

  enable_filestore = var.enable_filestore

  project_id  = local.project_id
  environment = var.environment
  domain      = "app"
  zone        = var.filestore_zone

  network_id        = local.network_id
  reserved_ip_range = local.managed_range_name
  kms_key_id        = local.kms_key_ids["filestore"]

  tier                = var.filestore_tier
  capacity_gb         = var.filestore_capacity_gb
  deletion_protection = var.deletion_protection

  labels = local.labels
}

# ---------------------------------------------------------------------------
# DR en dr_region: clúster GKE de respaldo, plan de restauración y respaldo de las VM.
# La réplica de Cloud SQL vive en module.cloud_sql (enable_sql_dr_replica).
# Procedimiento de conmutación: docs/runbooks/conmutacion-dr.md.
# ---------------------------------------------------------------------------

# Clúster zonal pequeño en la subred DR. Mientras enable_dr_cluster = false no existe (costo).
module "gke_dr" {
  count  = var.enable_dr_cluster ? 1 : 0
  source = "../../../../modules/gke"

  project_id  = local.project_id
  environment = var.environment
  domain      = "appdr" # banorte-prod-appdr-gke: distinto del clúster primario
  region      = var.dr_region
  regional    = false
  zone        = var.gke_dr_zone

  network_id          = local.network_id
  subnetwork_id       = local.dr_subnet_id
  pods_range_name     = local.dr_gke_pods_range
  services_range_name = local.dr_gke_services_range

  master_ipv4_cidr_block = var.gke_dr_master_cidr
  master_authorized_networks = concat(
    [
      { cidr_block = local.app_subnet_cidr, display_name = "subred-app" },
      { cidr_block = local.dr_subnet_cidr, display_name = "subred-dr" },
    ],
    var.gke_master_authorized_networks,
  )

  database_encryption_kms_key_id = local.kms_keys_dr["gke"]
  boot_disk_kms_key_id           = local.kms_keys_dr["pd"]
  service_account_email          = google_service_account.app["gke"].email

  machine_type   = local.gke_node_pool.machine_type
  disk_size_gb   = local.gke_node_pool.disk_size_gb
  node_count     = var.gke_dr_node_count
  min_node_count = var.gke_dr_node_count
  max_node_count = max(local.gke_node_pool.max_node_count, var.gke_dr_node_count)

  deletion_protection = var.deletion_protection

  # El agente de Backup for GKE hace falta para restaurar; el plan propio protege la carga
  # una vez conmutada.
  enable_backup_plan = true
  backup_kms_key_id  = local.kms_keys_dr["gke"]
  backup_retain_days = var.gke_backup_retain_days

  labels = local.labels

  depends_on = [google_binary_authorization_policy.this, google_project_iam_member.app]
}

# Restauración en el clúster de respaldo a partir del plan de respaldo del clúster primario
# (los respaldos se guardan en la región primaria; Backup for GKE restaura entre regiones).
# Se ejecuta a mano: terraform no crea restauraciones, solo el plan que las habilita.
resource "google_gke_backup_restore_plan" "dr" {
  provider = google-beta
  count    = var.enable_dr_cluster && var.enable_gke && var.enable_gke_backup_plan ? 1 : 0

  project     = local.project_id
  name        = "banorte-${var.environment}-appdr-gke-restore"
  location    = var.dr_region
  description = "Restaura en el clúster de respaldo los respaldos del clúster primario."
  backup_plan = module.gke[0].backup_plan_id
  cluster     = module.gke_dr[0].cluster_id
  labels      = local.labels

  restore_config {
    all_namespaces                   = true
    namespaced_resource_restore_mode = "DELETE_AND_RESTORE"
    volume_data_restore_policy       = "RESTORE_VOLUME_DATA_FROM_BACKUP"

    cluster_resource_restore_scope {
      all_group_kinds = true
    }

    cluster_resource_conflict_policy = "USE_EXISTING_VERSION"
  }
}

# Plan diario de Backup and DR para VM, en la bóveda común de 2-security (misma región que
# la bóveda). Los respaldos se conservan vm_backup_retention_days días.
module "vm_backup" {
  count  = var.enable_vm_backup_plan ? 1 : 0
  source = "../../../../modules/backup-dr"

  project_id         = local.project_id
  environment        = var.environment
  domain             = "app"
  location           = var.primary_region
  create_vault       = false
  existing_vault_id  = local.backup_vault_id
  create_backup_plan = true

  backup_retention_days = var.vm_backup_retention_days
  associations          = var.backup_vm_ids

  labels = local.labels
}

check "dr_red_lista" {
  assert {
    condition     = !var.enable_dr_cluster || (local.dr_subnet_id != null && local.dr_gke_pods_range != null && local.dr_gke_services_range != null)
    error_message = "enable_dr_cluster requiere que 3-networks/prod tenga la subred DR con los rangos dr-gke-pods y dr-gke-services: aplicar primero esa etapa."
  }
}

check "boveda_de_respaldo" {
  assert {
    condition     = !var.enable_vm_backup_plan || local.backup_vault_id != null
    error_message = "enable_vm_backup_plan requiere la salida backup_vault_id de 2-security."
  }
}

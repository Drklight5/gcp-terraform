locals {
  name = "banorte-${var.environment}-${var.domain}-${var.name_suffix}"

  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  # Flags de auditoría y registro que exige checkov (CKV_GCP_51-57, 108-111,
  # CKV2_GCP_13). Van como bloques fijos para que checkov las lea; las de
  # var.database_flags con el mismo nombre se ignoran.
  security_flag_names = [
    "log_checkpoints", "log_connections", "log_disconnections", "log_lock_waits",
    "log_min_messages", "log_min_error_statement", "log_temp_files",
    "log_min_duration_statement", "log_duration", "log_hostname", "log_statement",
    "cloudsql.enable_pgaudit", "pgaudit.log",
  ]

  extra_flags = { for k, v in var.database_flags : k => v if !contains(local.security_flag_names, k) }
}

resource "google_sql_database_instance" "primary" {
  project             = var.project_id
  name                = local.name
  region              = var.region
  database_version    = var.database_version
  encryption_key_name = var.kms_key_id
  deletion_protection = var.deletion_protection

  settings {
    # ENTERPRISE admite los tiers shared-core (db-f1-micro, db-g1-small);
    # ENTERPRISE_PLUS, el valor por defecto en PostgreSQL 16+, no.
    edition                     = "ENTERPRISE"
    tier                        = var.sql_tier
    availability_type           = var.availability_type
    disk_type                   = "PD_SSD"
    disk_size                   = var.disk_size_gb
    disk_autoresize             = true
    disk_autoresize_limit       = var.disk_autoresize_limit_gb
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = local.labels

    ip_configuration {
      ipv4_enabled       = false
      private_network    = var.network_id
      allocated_ip_range = var.allocated_ip_range
      ssl_mode           = var.ssl_mode
    }

    backup_configuration {
      enabled                        = true
      start_time                     = var.backup_start_time
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = var.transaction_log_retention_days

      backup_retention_settings {
        retained_backups = var.backup_retained_count
        retention_unit   = "COUNT"
      }
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_min_messages"
      value = "error"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
    database_flags {
      name  = "log_duration"
      value = "on"
    }
    database_flags {
      name  = "log_hostname"
      value = "on"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl"
    }
    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }
    database_flags {
      name  = "pgaudit.log"
      value = "ddl,role"
    }

    dynamic "database_flags" {
      for_each = local.extra_flags
      content {
        name  = database_flags.key
        value = database_flags.value
      }
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = false
      record_client_address   = false
    }

    maintenance_window {
      day          = 7
      hour         = 8
      update_track = "stable"
    }
  }
}

# Réplica de lectura en la región DR, cifrada con una llave de esa región.
resource "google_sql_database_instance" "dr_replica" {
  #checkov:skip=CKV_GCP_14:Las réplicas no admiten respaldos propios; los toma el primario.
  count = var.enable_dr_replica ? 1 : 0

  project              = var.project_id
  name                 = "${local.name}-dr"
  region               = var.dr_region
  database_version     = var.database_version
  master_instance_name = google_sql_database_instance.primary.name
  encryption_key_name  = var.dr_kms_key_id
  deletion_protection  = var.deletion_protection

  replica_configuration {
    failover_target = false
  }

  settings {
    edition                     = "ENTERPRISE"
    tier                        = var.sql_tier
    availability_type           = "ZONAL"
    disk_type                   = "PD_SSD"
    disk_size                   = var.disk_size_gb
    disk_autoresize             = true
    disk_autoresize_limit       = var.disk_autoresize_limit_gb
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = local.labels

    ip_configuration {
      ipv4_enabled       = false
      private_network    = var.network_id
      allocated_ip_range = var.allocated_ip_range
      ssl_mode           = var.ssl_mode
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }
    database_flags {
      name  = "log_connections"
      value = "on"
    }
    database_flags {
      name  = "log_disconnections"
      value = "on"
    }
    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }
    database_flags {
      name  = "log_min_messages"
      value = "error"
    }
    database_flags {
      name  = "log_min_error_statement"
      value = "error"
    }
    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
    database_flags {
      name  = "log_min_duration_statement"
      value = "-1"
    }
    database_flags {
      name  = "log_duration"
      value = "on"
    }
    database_flags {
      name  = "log_hostname"
      value = "on"
    }
    database_flags {
      name  = "log_statement"
      value = "ddl"
    }
    database_flags {
      name  = "cloudsql.enable_pgaudit"
      value = "on"
    }
    database_flags {
      name  = "pgaudit.log"
      value = "ddl,role"
    }

    dynamic "database_flags" {
      for_each = local.extra_flags
      content {
        name  = database_flags.key
        value = database_flags.value
      }
    }
  }
}

resource "google_sql_database" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.primary.name
  name     = var.database_name
}

# La contraseña se lee como recurso efímero (modules/secret) y llega al usuario
# por password_wo: no se guarda en el estado ni en el plan.
module "secret" {
  source = "./modules/secret"

  secret_id = var.app_password_secret_id
}

resource "google_sql_user" "app" {
  project             = var.project_id
  instance            = google_sql_database_instance.primary.name
  name                = var.app_user_name
  password_wo         = module.secret.secret_data
  password_wo_version = var.app_password_version
}

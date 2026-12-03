locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })
}

# google_backup_dr_backup_vault es GA en el proveedor google 8.x: no requiere google-beta.
resource "google_backup_dr_backup_vault" "this" {
  count = var.create_vault ? 1 : 0

  project         = var.project_id
  location        = var.location
  backup_vault_id = "banorte-${var.environment}-${var.domain}-vault"
  description     = var.description
  labels          = local.labels

  # Retención mínima de cada respaldo: se puede ampliar, no reducir.
  backup_minimum_enforced_retention_duration = "${var.minimum_retention_days * 86400}s"
  force_update                               = var.force_update

  access_restriction = var.access_restriction
  deletion_policy    = var.deletion_policy

  dynamic "encryption_config" {
    for_each = var.kms_key_id == null ? [] : [var.kms_key_id]

    content {
      kms_key_name = encryption_config.value
    }
  }
}

# La dirección cambió al agregar count: el estado existente se conserva.
moved {
  from = google_backup_dr_backup_vault.this
  to   = google_backup_dr_backup_vault.this[0]
}

locals {
  vault_id = var.create_vault ? google_backup_dr_backup_vault.this[0].id : var.existing_vault_id
  plan_id  = "banorte-${var.environment}-${var.domain}-${var.plan_name}"

  # Backup and DR exige que el plan esté en el mismo proyecto que la bóveda. Con una bóveda
  # existente (de otro proyecto) el plan va en el proyecto de esa bóveda; las asociaciones
  # van en el proyecto del recurso (project_id) y apuntan al plan.
  plan_project_id = var.create_vault ? var.project_id : try(split("/", var.existing_vault_id)[1], var.project_id)
}

# Plan de respaldo diario con retención configurable (30 días por defecto). El plan y la
# bóveda deben estar en la misma región y en el mismo proyecto.
resource "google_backup_dr_backup_plan" "this" {
  count = var.create_backup_plan ? 1 : 0

  project        = local.plan_project_id
  location       = var.location
  backup_plan_id = local.plan_id
  description    = "Respaldo diario de ${var.plan_resource_type}, retención de ${var.backup_retention_days} días."
  resource_type  = var.plan_resource_type
  backup_vault   = local.vault_id
  labels         = local.labels

  backup_rules {
    rule_id               = "diario"
    backup_retention_days = var.backup_retention_days

    standard_schedule {
      recurrence_type = "DAILY"
      time_zone       = var.backup_time_zone

      backup_window {
        start_hour_of_day = var.backup_start_hour
        end_hour_of_day   = var.backup_start_hour + var.backup_window_hours
      }
    }
  }

  lifecycle {
    precondition {
      condition     = var.create_vault ? var.backup_retention_days >= var.minimum_retention_days : true
      error_message = "backup_retention_days no puede ser menor que minimum_retention_days de la bóveda."
    }

    precondition {
      condition     = var.create_vault || var.existing_vault_id != null
      error_message = "Con create_vault = false hay que indicar existing_vault_id."
    }
  }
}

# Asociación del plan a cada recurso (una por clave de associations). Requiere el permiso
# backupdr.backupVaults.associate sobre la bóveda para la cuenta que aplica.
resource "google_backup_dr_backup_plan_association" "this" {
  for_each = var.create_backup_plan ? var.associations : {}

  project                    = var.project_id
  location                   = var.location
  backup_plan_association_id = "${local.plan_id}-${each.key}"
  resource                   = each.value
  resource_type              = var.plan_resource_type
  backup_plan                = google_backup_dr_backup_plan.this[0].name
}

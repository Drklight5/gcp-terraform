locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })
}

# google_backup_dr_backup_vault es GA en el proveedor google 8.x: no requiere google-beta.
resource "google_backup_dr_backup_vault" "this" {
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

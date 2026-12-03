output "backup_vault_id" {
  description = "ID de la bóveda (projects/<p>/locations/<l>/backupVaults/<id>)."
  value       = local.vault_id
}

output "backup_vault_name" {
  description = "Nombre corto de la bóveda (banorte-<entorno>-<dominio>-vault)."
  value       = one(google_backup_dr_backup_vault.this[*].backup_vault_id)
}

output "service_account" {
  description = "Cuenta de servicio de la bóveda, que usan los planes de respaldo."
  value       = one(google_backup_dr_backup_vault.this[*].service_account)
}

output "backup_plan_id" {
  description = "ID del plan de respaldo; null con create_backup_plan = false."
  value       = one(google_backup_dr_backup_plan.this[*].name)
}

output "association_ids" {
  description = "ID de cada asociación plan-recurso, por clave."
  value       = { for k, a in google_backup_dr_backup_plan_association.this : k => a.name }
}

output "backup_plan_project_id" {
  description = "Proyecto donde vive el plan de respaldo (el de la bóveda); null con create_backup_plan = false."
  value       = var.create_backup_plan ? local.plan_project_id : null
}

output "backup_vault_id" {
  description = "ID de la bóveda (projects/<p>/locations/<l>/backupVaults/<id>)."
  value       = google_backup_dr_backup_vault.this.id
}

output "backup_vault_name" {
  description = "Nombre corto de la bóveda (banorte-<entorno>-<dominio>-vault)."
  value       = google_backup_dr_backup_vault.this.backup_vault_id
}

output "service_account" {
  description = "Cuenta de servicio de la bóveda, que usan los planes de respaldo."
  value       = google_backup_dr_backup_vault.this.service_account
}

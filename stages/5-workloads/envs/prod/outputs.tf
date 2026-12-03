output "app_project_id" {
  description = "Proyecto de servicio donde viven los recursos de este entorno."
  value       = local.project_id
}

output "lb_external_ip" {
  description = "IP global del balanceador HTTPS (null si está apagado)."
  value       = try(module.load_balancer[0].external_ip_address, null)
}

output "lb_external_url" {
  description = "URL HTTPS del balanceador global por IP. Con ssl_mode = self_signed, probar con curl -k."
  value       = try(module.load_balancer[0].external_url, null)
}

output "lb_internal_ip" {
  description = "IP privada del balanceador interno (null si está apagado)."
  value       = try(module.load_balancer[0].internal_ip_address, null)
}

output "cloud_armor_policy" {
  description = "Nombre de la política de Cloud Armor (null si está apagada)."
  value       = try(module.cloud_armor[0].name, null)
}

output "cloud_run_uri" {
  description = "URI de Cloud Run (solo alcanzable por el balanceador: ingreso INTERNAL_LOAD_BALANCER)."
  value       = try(module.cloud_run[0].service_uri, null)
}

output "gke_cluster_name" {
  description = "Nombre del clúster GKE (null si está apagado)."
  value       = try(module.gke[0].cluster_name, null)
}

output "cloud_sql_connection_name" {
  description = "Nombre de conexión de Cloud SQL, para el Auth Proxy (null si está apagado)."
  value       = try(module.cloud_sql[0].connection_name, null)
}

output "cloud_sql_private_ip" {
  description = "IP privada de Cloud SQL (null si está apagado)."
  value       = try(module.cloud_sql[0].private_ip_address, null)
}

output "memorystore_host" {
  description = "Host de Memorystore (null si está apagado). La auth_string no se expone: sale del módulo si hace falta."
  value       = try(module.memorystore[0].host, null)
}

output "storage_bucket" {
  description = "Nombre del bucket de datos (null si está apagado)."
  value       = try(module.storage[0].name, null)
}

output "filestore_ip_addresses" {
  description = "IP de Filestore (vacío si está apagado)."
  value       = module.filestore.ip_addresses
}

output "dr_cluster_name" {
  description = "Nombre del clúster GKE de respaldo (null con enable_dr_cluster = false)."
  value       = try(module.gke_dr[0].cluster_name, null)
}

output "dr_restore_plan" {
  description = "Plan de restauración de Backup for GKE en dr_region (null si no aplica)."
  value       = try(google_gke_backup_restore_plan.dr[0].name, null)
}

output "vm_backup_plan_id" {
  description = "ID del plan diario de Backup and DR para VM (null si está apagado)."
  value       = try(module.vm_backup[0].backup_plan_id, null)
}

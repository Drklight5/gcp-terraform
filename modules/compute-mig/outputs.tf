output "instance_template_id" {
  description = "ID de la plantilla de instancia."
  value       = google_compute_instance_template.this.id
}

output "instance_group" {
  description = "URL del grupo de instancias administrado (backend del balanceador)."
  value       = google_compute_region_instance_group_manager.this.instance_group
}

output "instance_group_manager_id" {
  description = "ID del grupo de instancias administrado."
  value       = google_compute_region_instance_group_manager.this.id
}

output "health_check_id" {
  description = "ID del health check del autohealing."
  value       = google_compute_region_health_check.this.id
}

output "autoscaler_id" {
  description = "ID del autoescalador regional."
  value       = google_compute_region_autoscaler.this.id
}

output "perimeter_id" {
  description = "ID del perímetro (accessPolicies/<id>/servicePerimeters/<nombre>)."
  value       = google_access_context_manager_service_perimeter.this.id
}

output "perimeter_name" {
  description = "Nombre del perímetro (el segmento final del ID)."
  value       = local.perimeter_name
}

output "mode" {
  description = "dry_run si la configuración está en spec; enforced si está en status."
  value       = var.enforce ? "enforced" : "dry_run"
}

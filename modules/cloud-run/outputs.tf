output "service_id" {
  description = "ID del servicio de Cloud Run."
  value       = google_cloud_run_v2_service.this.id
}

output "service_name" {
  description = "Nombre del servicio de Cloud Run."
  value       = google_cloud_run_v2_service.this.name
}

output "service_uri" {
  description = "URI del servicio (solo alcanzable según var.ingress)."
  value       = google_cloud_run_v2_service.this.uri
}

output "neg_id" {
  description = "ID del NEG serverless, para el backend del balanceador."
  value       = google_compute_region_network_endpoint_group.this.id
}

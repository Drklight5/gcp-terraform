output "endpoint_id" {
  description = "ID del endpoint de Cloud IDS; null si enable_cloud_ids = false."
  value       = one(google_cloud_ids_endpoint.this[*].id)
}

output "endpoint_forwarding_rule" {
  description = "Regla de reenvío del endpoint (colector del espejo); null si enable_cloud_ids = false."
  value       = one(google_cloud_ids_endpoint.this[*].endpoint_forwarding_rule)
}

output "packet_mirroring_id" {
  description = "ID del espejo de paquetes; null si enable_cloud_ids = false."
  value       = one(google_compute_packet_mirroring.this[*].id)
}

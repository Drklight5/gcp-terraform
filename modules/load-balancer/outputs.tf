output "external_ip_address" {
  description = "IP global del balanceador HTTPS (null si enable_external = false)."
  value       = try(google_compute_global_address.this[0].address, null)
}

output "external_url" {
  description = "URL HTTPS del balanceador global por IP (null si enable_external = false)."
  value       = try("https://${google_compute_global_address.this[0].address}", null)
}

output "external_url_map_id" {
  description = "ID del URL map del balanceador global."
  value       = try(google_compute_url_map.external[0].id, null)
}

output "external_url_map_name" {
  description = "Nombre del URL map del balanceador global, para filtrar sus métricas (null si enable_external = false)."
  value       = try(google_compute_url_map.external[0].name, null)
}

output "external_backend_service_ids" {
  description = "IDs de los backend services globales, por nombre de backend."
  value       = { for k, b in google_compute_backend_service.external : k => b.id }
}

output "ssl_certificate_id" {
  description = "ID del certificado del balanceador global."
  value       = try(var.ssl_mode == "managed" ? google_compute_managed_ssl_certificate.managed[0].id : google_compute_ssl_certificate.self_signed[0].id, null)
}

output "internal_ip_address" {
  description = "IP privada del balanceador interno (null si enable_internal = false)."
  value       = try(google_compute_address.internal[0].address, null)
}

output "internal_backend_service_ids" {
  description = "IDs de los backend services regionales del balanceador interno, por nombre de backend."
  value       = { for k, b in google_compute_region_backend_service.internal : k => b.id }
}

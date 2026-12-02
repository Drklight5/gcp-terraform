output "id" {
  description = "ID de la instancia."
  value       = google_redis_instance.this.id
}

output "name" {
  description = "Nombre de la instancia."
  value       = google_redis_instance.this.name
}

output "host" {
  description = "IP privada del endpoint principal."
  value       = google_redis_instance.this.host
}

output "port" {
  description = "Puerto del endpoint principal."
  value       = google_redis_instance.this.port
}

output "server_ca_certs" {
  description = "Certificados de la CA del servidor, para validar TLS en el cliente."
  value       = google_redis_instance.this.server_ca_certs
}

output "auth_string" {
  description = "Cadena de AUTH. Sensible: queda en el estado de Terraform (el recurso no tiene variante de solo escritura)."
  value       = google_redis_instance.this.auth_string
  sensitive   = true
}

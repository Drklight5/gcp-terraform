output "id" {
  description = "ID de la política (projects/<proyecto>/global/securityPolicies/<nombre>), para el backend service."
  value       = google_compute_security_policy.this.id
}

output "name" {
  description = "Nombre de la política."
  value       = google_compute_security_policy.this.name
}

output "self_link" {
  description = "Self-link de la política."
  value       = google_compute_security_policy.this.self_link
}

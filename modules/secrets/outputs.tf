output "secret_ids" {
  description = "ID completo de cada secreto (projects/<p>/secrets/<id>), por nombre corto."
  value       = { for name, s in google_secret_manager_secret.this : name => s.id }
}

output "secret_names" {
  description = "ID corto de cada secreto (banorte-<entorno>-<dominio>-<nombre>), por nombre corto."
  value       = { for name, s in google_secret_manager_secret.this : name => s.secret_id }
}

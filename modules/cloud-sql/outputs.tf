output "instance_name" {
  description = "Nombre de la instancia primaria."
  value       = google_sql_database_instance.primary.name
}

output "connection_name" {
  description = "Nombre de conexión de la primaria (<proyecto>:<región>:<instancia>), para Cloud SQL Auth Proxy o los conectores."
  value       = google_sql_database_instance.primary.connection_name
}

output "private_ip_address" {
  description = "IP privada de la primaria."
  value       = google_sql_database_instance.primary.private_ip_address
}

output "dr_replica_connection_name" {
  description = "Nombre de conexión de la réplica DR; null sin réplica."
  value       = try(google_sql_database_instance.dr_replica[0].connection_name, null)
}

output "dr_replica_private_ip_address" {
  description = "IP privada de la réplica DR; null sin réplica."
  value       = try(google_sql_database_instance.dr_replica[0].private_ip_address, null)
}

output "database_name" {
  description = "Nombre de la base de datos de la aplicación."
  value       = google_sql_database.app.name
}

output "app_user_name" {
  description = "Usuario de la aplicación. La contraseña está en el secreto app_password_secret_id."
  value       = google_sql_user.app.name
}

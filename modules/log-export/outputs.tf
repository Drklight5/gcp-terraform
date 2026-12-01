output "sink_name" {
  description = "Nombre del sink de la organización."
  value       = google_logging_organization_sink.this.name
}

output "writer_identity" {
  description = "Identidad con la que el sink escribe en el bucket de logs."
  value       = google_logging_organization_sink.this.writer_identity
}

output "bucket_name" {
  description = "Ruta del bucket de logs: projects/<p>/locations/<l>/buckets/<b>."
  value       = "projects/${var.logging_project_id}/${local.bucket_path}"

  depends_on = [google_logging_project_bucket_config.this]
}

output "destination" {
  description = "Destino configurado en el sink."
  value       = google_logging_organization_sink.this.destination
}

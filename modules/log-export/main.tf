locals {
  prefix      = "banorte-${var.environment}-${var.domain}"
  bucket_id   = "${local.prefix}-audit-logs"
  bucket_path = "locations/${var.location}/buckets/${local.bucket_id}"
}

# Los recursos de este módulo no admiten etiquetas.
resource "google_logging_project_bucket_config" "this" {
  project        = var.logging_project_id
  location       = var.location
  bucket_id      = local.bucket_id
  description    = "Logs de auditoría de la organización."
  retention_days = var.retention_days
  locked         = var.locked

  dynamic "cmek_settings" {
    for_each = var.kms_key_id == null ? [] : [var.kms_key_id]
    content {
      kms_key_name = cmek_settings.value
    }
  }
}

resource "google_logging_organization_sink" "this" {
  org_id           = var.org_id
  name             = "${local.prefix}-audit-sink"
  description      = "Exporta los logs de auditoría de la organización al proyecto de logging."
  include_children = true
  filter           = var.filter

  # Las referencias al bucket obligan a crearlo antes que el sink.
  destination = "logging.googleapis.com/projects/${google_logging_project_bucket_config.this.project}/locations/${google_logging_project_bucket_config.this.location}/buckets/${google_logging_project_bucket_config.this.bucket_id}"
}

# La identidad del sink solo puede escribir en este bucket.
resource "google_project_iam_member" "sink_writer" {
  project = var.logging_project_id
  role    = "roles/logging.bucketWriter"
  member  = google_logging_organization_sink.this.writer_identity

  condition {
    title       = "${local.prefix}-audit-sink-writer"
    description = "Escritura limitada al bucket de logs de auditoría."
    expression  = "resource.name.endsWith(\"${local.bucket_path}\")"
  }
}

locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })
}

resource "google_redis_instance" "this" {
  project        = var.project_id
  name           = "banorte-${var.environment}-${var.domain}-${var.name_suffix}"
  region         = var.region
  location_id    = var.zone
  tier           = var.tier
  memory_size_gb = var.memory_size_gb
  redis_version  = var.redis_version
  labels         = local.labels

  # Solo red privada: acceso a servicios privados sobre la VPC recibida.
  authorized_network = var.network_id
  connect_mode       = "PRIVATE_SERVICE_ACCESS"
  reserved_ip_range  = var.reserved_ip_range

  # AUTH y TLS. El cliente necesita la CA de server_ca_certs.
  auth_enabled            = true
  transit_encryption_mode = "SERVER_AUTHENTICATION"

  customer_managed_key = var.kms_key_id
  deletion_protection  = var.deletion_protection
}

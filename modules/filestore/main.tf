locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })
}

# Apagado por defecto: Filestore cobra por la capacidad mínima del tier
# (1 TiB en BASIC_HDD) aunque no se use.
resource "google_filestore_instance" "this" {
  count = var.enable_filestore ? 1 : 0

  project                     = var.project_id
  name                        = "banorte-${var.environment}-${var.domain}-${var.name_suffix}"
  location                    = var.zone
  tier                        = var.tier
  kms_key_name                = var.kms_key_id
  deletion_protection_enabled = var.deletion_protection
  labels                      = local.labels

  file_shares {
    name        = var.share_name
    capacity_gb = var.capacity_gb
  }

  networks {
    network           = var.network_id
    modes             = ["MODE_IPV4"]
    connect_mode      = "PRIVATE_SERVICE_ACCESS"
    reserved_ip_range = var.reserved_ip_range
  }
}

locals {
  region = join("-", slice(split("-", var.zone), 0, 2))
  name   = "banorte-${var.environment}-${var.domain}-ids"
}

# Cloud IDS necesita acceso privado a servicios (servicenetworking) en la VPC;
# este módulo no lo crea. El endpoint tarda varios minutos en crearse.
# Ni el endpoint ni el espejo admiten labels (OPA los exime).
resource "google_cloud_ids_endpoint" "this" {
  count = var.enable_cloud_ids ? 1 : 0

  project           = var.project_id
  name              = local.name
  location          = var.zone
  network           = var.network_id
  severity          = var.severity
  threat_exceptions = length(var.threat_exceptions) > 0 ? var.threat_exceptions : null
  description       = "Detección de intrusiones de ${var.environment}."
}

# Envía una copia del tráfico al balanceador interno que Cloud IDS crea.
resource "google_compute_packet_mirroring" "this" {
  count = var.enable_cloud_ids ? 1 : 0

  project     = var.project_id
  name        = "${local.name}-mirror"
  region      = local.region
  description = "Espejo hacia Cloud IDS (${local.name})."

  network {
    url = var.network_id
  }

  collector_ilb {
    url = google_cloud_ids_endpoint.this[0].endpoint_forwarding_rule
  }

  mirrored_resources {
    tags = length(var.mirrored_tags) > 0 ? var.mirrored_tags : null

    dynamic "subnetworks" {
      for_each = toset(var.mirrored_subnetworks)
      content {
        url = subnetworks.value
      }
    }

    dynamic "instances" {
      for_each = toset(var.mirrored_instances)
      content {
        url = instances.value
      }
    }
  }

  filter {
    cidr_ranges = length(var.mirror_cidr_ranges) > 0 ? var.mirror_cidr_ranges : ["0.0.0.0/0"]
    direction   = var.mirror_direction
  }
}

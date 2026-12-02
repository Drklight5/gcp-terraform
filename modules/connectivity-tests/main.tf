locals {
  labels = merge(var.labels, { managed_by = "terraform" })
}

# Terraform solo crea la prueba: el proveedor no expone el resultado del
# análisis (reachability_details). expected_result queda en la etiqueta
# expected_result y en la salida expected_results para compararlo con
# `gcloud network-management connectivity-tests describe`.
resource "google_network_management_connectivity_test" "this" {
  for_each = var.connectivity_tests

  project     = var.project_id
  name        = "banorte-${var.environment}-${var.domain}-ct-${each.key}"
  description = each.value.description != "" ? each.value.description : "Prueba ${each.key}."
  protocol    = each.value.protocol

  labels = merge(local.labels, { expected_result = lower(each.value.expected_result) })

  source {
    instance   = each.value.source.instance
    ip_address = each.value.source.ip_address
    network    = each.value.source.network
    project_id = each.value.source.project_id
  }

  destination {
    instance   = each.value.destination.instance
    ip_address = each.value.destination.ip_address
    fqdn       = each.value.destination.fqdn
    network    = each.value.destination.network
    project_id = each.value.destination.project_id
    port       = each.value.port
  }
}

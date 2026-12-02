locals {
  # Sin network, la etiqueta sirve en todas las VPC de la organización.
  purpose_data = var.network == null ? { organization = "auto" } : { network = var.network }
}

# Etiquetas seguras (secure tags) para firewall. Son recursos de Resource
# Manager: no admiten las etiquetas (labels) obligatorias.
# purpose y purpose_data no se pueden cambiar después de crear la llave.
resource "google_tags_tag_key" "this" {
  parent       = var.parent
  short_name   = "banorte-${var.environment}-${var.domain}-fw"
  description  = "Rol de la carga para políticas de firewall."
  purpose      = "GCE_FIREWALL"
  purpose_data = local.purpose_data
}

resource "google_tags_tag_value" "this" {
  for_each = var.tag_values

  parent      = google_tags_tag_key.this.id
  short_name  = each.key
  description = each.value
}

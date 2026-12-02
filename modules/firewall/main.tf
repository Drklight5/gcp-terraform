locals {
  # Sin network, la etiqueta sirve en todas las VPC de la organización.
  purpose_data = var.network == null ? { organization = "auto" } : { network = var.network }

  # Con existing_tag_value_ids no se crean etiquetas: se usan las que ya existen
  # (por ejemplo las de 1-org) y las políticas apuntan a ellas.
  create_tags = var.existing_tag_value_ids == null

  tag_value_ids = local.create_tags ? { for name, v in google_tags_tag_value.this : name => v.id } : var.existing_tag_value_ids
}

# Etiquetas seguras (secure tags) para firewall. Son recursos de Resource
# Manager: no admiten las etiquetas (labels) obligatorias.
# purpose y purpose_data no se pueden cambiar después de crear la llave.
resource "google_tags_tag_key" "this" {
  count = local.create_tags ? 1 : 0

  parent       = var.parent
  short_name   = "banorte-${var.environment}-${var.domain}-fw"
  description  = "Rol de la carga para políticas de firewall."
  purpose      = "GCE_FIREWALL"
  purpose_data = local.purpose_data
}

# La llave pasó de un recurso único a uno con count: sin esto, 1-org la recrearía.
moved {
  from = google_tags_tag_key.this
  to   = google_tags_tag_key.this[0]
}

resource "google_tags_tag_value" "this" {
  for_each = local.create_tags ? var.tag_values : {}

  parent      = google_tags_tag_key.this[0].id
  short_name  = each.key
  description = each.value
}

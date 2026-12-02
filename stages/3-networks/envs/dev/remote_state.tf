# Único punto de lectura de otras etapas y raíces, traducido a locals: el resto de
# la raíz solo usa local.*.
data "terraform_remote_state" "org" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

# El hub se aplica antes que los entornos (apply.yml): de él salen el hub NCC y la VPC hub.
data "terraform_remote_state" "hub" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "3-networks/hub"
  }

  # Mientras el hub no se haya aplicado, el estado está vacío y las salidas no existen:
  # estos valores dejan que el plan (pr-plan) se evalúe. Aplicar con ellos falla en la API.
  defaults = {
    ncc_hub_id        = "projects/pendiente/locations/global/hubs/pendiente-aplicar-hub"
    network_self_link = "https://www.googleapis.com/compute/v1/projects/pendiente/global/networks/pendiente-aplicar-hub"
  }
}

locals {
  # Con project_layout = single de 1-org todas las claves apuntan al mismo proyecto.
  project_id = data.terraform_remote_state.org.outputs.project_ids["dev_net_spoke"]

  # IDs de las etiquetas seguras de firewall (tagValues/<n>): web, app, db y admin.
  tag_value_ids = data.terraform_remote_state.org.outputs.tag_value_ids

  # Según connectivity_mode, el hub NCC (ncc) o la VPC hub (peering).
  hub_ncc_hub_id        = var.connectivity_mode == "ncc" ? data.terraform_remote_state.hub.outputs.ncc_hub_id : ""
  hub_network_self_link = var.connectivity_mode == "peering" ? data.terraform_remote_state.hub.outputs.network_self_link : ""
}

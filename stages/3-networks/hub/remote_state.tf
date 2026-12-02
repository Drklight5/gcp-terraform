# Único punto de lectura de otras etapas y raíces, traducido a locals: el resto de
# la raíz solo usa local.*.
data "terraform_remote_state" "org" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

data "terraform_remote_state" "security" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

# Solo con connect_onprem_sim: sin el estado de onprem-sim, Terraform no lo trata
# como vacío (error "Unable to find remote state"), así que la lectura es opcional.
# Los defaults cubren el caso de un estado que existe pero aún no publica estas salidas.
data "terraform_remote_state" "onprem_sim" {
  count   = var.connect_onprem_sim ? 1 : 0
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "3-networks/onprem-sim"
  }

  defaults = {
    vpn_gateway_self_link    = null
    dns_inbound_forwarder_ip = null
  }
}

# Redes de los entornos que ya se aplicaron (dns_envs), para las zonas de peering.
data "terraform_remote_state" "envs" {
  for_each = toset(var.dns_envs)
  backend  = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "3-networks/${each.key}"
  }
}

locals {
  # Con project_layout = single de 1-org todas las claves apuntan al mismo proyecto.
  project_id = data.terraform_remote_state.org.outputs.project_ids["common_net_hub"]

  # IDs de las etiquetas seguras de firewall (tagValues/<n>): web, app, db y admin.
  tag_value_ids = data.terraform_remote_state.org.outputs.tag_value_ids

  # ID completo del secreto (projects/<p>/secrets/<id>); el valor se carga fuera de Terraform.
  # null mientras 2-security no lo cree: solo hace falta con connect_onprem_sim.
  vpn_secret_id = try(data.terraform_remote_state.security.outputs.secret_ids["vpn-shared-secret"], null)

  # Gateway HA VPN y DNS de onprem-sim. null hasta que onprem-sim los publique.
  onprem_sim_outputs = try(data.terraform_remote_state.onprem_sim[0].outputs, {})
  onprem_gateway     = try(local.onprem_sim_outputs.vpn_gateway_self_link, null)
  onprem_dns_ip      = try(local.onprem_sim_outputs.dns_inbound_forwarder_ip, null) != null ? local.onprem_sim_outputs.dns_inbound_forwarder_ip : var.onprem_dns_ip

  # VPC de cada entorno ya aplicado.
  env_network_ids = { for e, s in data.terraform_remote_state.envs : e => s.outputs.network_self_link }
}

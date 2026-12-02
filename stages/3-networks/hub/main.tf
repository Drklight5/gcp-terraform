# El proyecto semilla es el proyecto de cuota y de facturación de las APIs.
provider "google" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

provider "google-beta" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

locals {
  # Etiquetas completas (env, app, owner, cost_center, managed_by) para todo recurso que las acepte.
  labels = merge(var.labels, {
    env        = "hub"
    managed_by = "terraform"
  })
}

module "hub" {
  source = "../../../modules/network-hub"

  project_id        = local.project_id
  primary_region    = var.primary_region
  dr_region         = var.dr_region
  hub_cidr_primary  = var.subnet_cidrs.primary
  hub_cidr_dr       = var.subnet_cidrs.dr
  connectivity_mode = var.connectivity_mode
  bgp_asn           = var.bgp_asn
  labels            = local.labels
}

# Falla con un mensaje claro si se activa connect_onprem_sim antes de que onprem-sim
# publique su gateway en el estado (se aplica una vez con create_tunnels = false).
resource "terraform_data" "onprem_sim_ready" {
  count = var.connect_onprem_sim ? 1 : 0

  lifecycle {
    precondition {
      condition     = local.onprem_gateway != null && local.onprem_dns_ip != null
      error_message = "El estado de 3-networks/onprem-sim no tiene vpn_gateway_self_link o dns_inbound_forwarder_ip. Aplica onprem-sim primero (ENABLE_ONPREM_SIM = true, create_tunnels = false) o fija onprem_dns_ip; ver el README de la etapa."
    }
  }
}

# Segunda pasada: necesita el gateway de onprem-sim (o el datacenter real).
module "hybrid" {
  source = "../../../modules/hybrid-connectivity"
  count  = var.connect_onprem_sim ? 1 : 0

  project_id            = local.project_id
  network               = module.hub.network_id
  router_id             = module.hub.router_ids["primary"]
  gcp_ranges            = concat([var.hub_cidr], values(var.spoke_cidrs))
  peer_asn              = var.onprem_asn
  peer_gcp_gateway      = local.onprem_gateway
  shared_secret_id      = local.vpn_secret_id
  shared_secret_version = var.shared_secret_version
  connectivity_mode     = var.connectivity_mode
  ncc_hub_id            = module.hub.ncc_hub_id
  labels                = local.labels

  depends_on = [terraform_data.onprem_sim_ready]
}

# corp.local se reenvía al DNS de onprem-sim por la VPN; los entornos ya aplicados
# (dns_envs) reciben su zona privada y las zonas de peering hacia el hub.
module "dns" {
  source = "../../../modules/dns"
  count  = var.connect_onprem_sim ? 1 : 0

  project_id      = local.project_id
  hub_network_id  = module.hub.network_id
  env_network_ids = local.env_network_ids
  onprem_dns_ip   = local.onprem_dns_ip
  labels          = local.labels

  # Las zonas de reenvío necesitan la ruta de la VPN hacia el datacenter.
  depends_on = [module.hybrid]
}

# Política jerárquica de la organización. Las etiquetas son las de 1-org
# (existing_tag_value_ids): el módulo no crea llave ni valores. Con goto_next, la
# entrada que ninguna regla permite pasa a la política de red de cada VPC.
module "firewall" {
  source = "../../../modules/firewall"

  parent                      = "organizations/${var.org_id}"
  environment                 = "common"
  domain                      = "net"
  existing_tag_value_ids      = local.tag_value_ids
  enable_hierarchical_policy  = true
  hierarchical_default_action = "goto_next"
  iap_target_tags             = ["admin"]
  onprem_cidrs                = var.onprem_cidrs
  onprem_allowed_tags         = ["web", "admin"]
}

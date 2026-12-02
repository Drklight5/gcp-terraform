locals {
  router_parts = split("/", var.router_id)
  region       = local.router_parts[3]
  router_name  = local.router_parts[5]

  common_labels = merge(
    { env = var.environment, managed_by = "terraform" },
    var.labels
  )

  # Rangos de GCP más los que el datacenter necesita para resolver nombres y
  # llegar a las APIs de Google por restricted.googleapis.com.
  advertised_ranges = {
    for r in distinct(concat(var.gcp_ranges, ["35.199.192.0/19", "199.36.153.4/30"])) : r => (
      r == "35.199.192.0/19" ? "Origen de las consultas de Cloud DNS (reenvío)" :
      r == "199.36.153.4/30" ? "restricted.googleapis.com" :
      "Rango de GCP"
    )
  }

  tunnels = { for i in range(2) : tostring(i) => i }

  use_external_gateway = var.peer_gcp_gateway == null
}

# Gateway HA VPN con sus dos interfaces.
resource "google_compute_ha_vpn_gateway" "this" {
  project = var.project_id
  name    = "banorte-${var.environment}-net-vpngw-${local.region}"
  region  = local.region
  network = var.network
  labels  = local.common_labels
}

# Gateway del datacenter cuando no es de GCP.
resource "google_compute_external_vpn_gateway" "peer" {
  count = local.use_external_gateway ? 1 : 0

  project         = var.project_id
  name            = "banorte-${var.environment}-net-peergw-${local.region}"
  redundancy_type = length(var.peer_external_ips) == 2 ? "TWO_IPS_REDUNDANCY" : "SINGLE_IP_INTERNALLY_REDUNDANT"
  labels          = local.common_labels

  dynamic "interface" {
    for_each = var.peer_external_ips
    content {
      id         = interface.key
      ip_address = interface.value
    }
  }
}

# La llave se lee como recurso efímero (modules/secret) y llega a los túneles por
# un atributo de solo escritura: el valor no se guarda en el estado ni en el plan.
module "secret" {
  source = "./modules/secret"

  secret_id = var.shared_secret_id
}

resource "google_compute_vpn_tunnel" "this" {
  for_each = local.tunnels

  project                         = var.project_id
  name                            = "banorte-${var.environment}-net-vpntun-${local.region}-${each.key}"
  region                          = local.region
  vpn_gateway                     = google_compute_ha_vpn_gateway.this.id
  vpn_gateway_interface           = each.value
  peer_gcp_gateway                = var.peer_gcp_gateway
  peer_external_gateway           = local.use_external_gateway ? google_compute_external_vpn_gateway.peer[0].id : null
  peer_external_gateway_interface = local.use_external_gateway ? min(each.value, length(var.peer_external_ips) - 1) : null
  router                          = var.router_id
  ike_version                     = var.ike_version
  shared_secret_wo                = module.secret.secret_data
  shared_secret_wo_version        = var.shared_secret_version
  labels                          = local.common_labels
}

resource "google_compute_router_interface" "this" {
  for_each = local.tunnels

  project    = var.project_id
  name       = "banorte-${var.environment}-net-if-${local.region}-${each.key}"
  region     = local.region
  router     = local.router_name
  ip_range   = "${cidrhost(var.bgp_link_cidrs[each.value], 1)}/30"
  vpn_tunnel = google_compute_vpn_tunnel.this[each.key].name
}

resource "google_compute_router_peer" "this" {
  for_each = local.tunnels

  project         = var.project_id
  name            = "banorte-${var.environment}-net-bgp-${local.region}-${each.key}"
  region          = local.region
  router          = local.router_name
  interface       = google_compute_router_interface.this[each.key].name
  peer_ip_address = cidrhost(var.bgp_link_cidrs[each.value], 2)
  peer_asn        = var.peer_asn

  advertise_mode = "CUSTOM"

  dynamic "advertised_ip_ranges" {
    for_each = local.advertised_ranges
    content {
      range       = advertised_ip_ranges.key
      description = advertised_ip_ranges.value
    }
  }
}

# Radio híbrido de NCC. Va en el grupo center de la topología STAR: las rutas de
# un radio del grupo center se propagan a las tablas center y edge, y los radios
# VPC de los entornos están en edge. En edge solo llegarían a center.
resource "google_network_connectivity_spoke" "hybrid" {
  count = var.connectivity_mode == "ncc" ? 1 : 0

  project  = var.project_id
  name     = "banorte-${var.environment}-ncc-spoke-vpn-${local.region}"
  location = local.region
  hub      = var.ncc_hub_id
  group    = "${var.ncc_hub_id}/groups/center"
  labels   = local.common_labels

  linked_vpn_tunnels {
    uris                       = [for t in google_compute_vpn_tunnel.this : t.self_link]
    site_to_site_data_transfer = var.ncc_site_to_site_data_transfer
  }

  depends_on = [google_compute_router_peer.this]
}

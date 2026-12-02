provider "google" {
  project = local.project_id
  region  = var.primary_region
}

locals {
  region = var.primary_region
  zone   = "${var.primary_region}-a"

  # Etiquetas completas (env, app, owner, cost_center, managed_by) para todo recurso que las acepte.
  labels = merge(var.labels, {
    env        = "common"
    managed_by = "terraform"
  })

  # Gateway HA VPN del hub, con el nombre que le da modules/hybrid-connectivity.
  hub_vpn_gateway = "https://www.googleapis.com/compute/v1/projects/${local.project_id}/regions/${local.region}/vpnGateways/banorte-hub-net-vpngw-${local.region}"

  # Dos túneles (uno por interfaz del gateway). Con create_tunnels = false no hay túneles ni sesiones BGP.
  tunnels = var.create_tunnels ? { for i in range(2) : tostring(i) => i } : {}
}

resource "google_compute_network" "onprem" {
  project                 = local.project_id
  name                    = "banorte-onprem-net-vpc"
  auto_create_subnetworks = false
  #checkov:skip=CKV2_GCP_18:Demo desechable: la VPC simulada solo usa las reglas de firewall de esta raíz.
}

resource "google_compute_subnetwork" "onprem" {
  project                  = local.project_id
  name                     = "banorte-onprem-net-subnet"
  region                   = local.region
  network                  = google_compute_network.onprem.id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# La VM acepta ping solo desde los rangos de GCP.
resource "google_compute_firewall" "icmp" {
  project   = local.project_id
  name      = "banorte-onprem-net-fw-allow-icmp"
  network   = google_compute_network.onprem.id
  direction = "INGRESS"
  priority  = 1000

  source_ranges = var.gcp_cidrs

  allow {
    protocol = "icmp"
  }

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "onprem" {
  project = local.project_id
  name    = "banorte-onprem-net-router-${local.region}"
  region  = local.region
  network = google_compute_network.onprem.id

  bgp {
    asn = var.onprem_asn
  }
}

# HA VPN hacia el hub. El gateway se crea siempre; los túneles, cuando el hub ya tiene el suyo.
resource "google_compute_ha_vpn_gateway" "onprem" {
  project = local.project_id
  name    = "banorte-onprem-net-vpngw-${local.region}"
  region  = local.region
  network = google_compute_network.onprem.id
  labels  = local.labels
}

# La misma llave que usa el hub, leída como recurso efímero (no queda en el estado).
module "secret" {
  source = "./modules/secret"
  count  = var.create_tunnels ? 1 : 0

  secret_id = local.vpn_secret_id
}

resource "google_compute_vpn_tunnel" "onprem" {
  for_each = local.tunnels

  project                  = local.project_id
  name                     = "banorte-onprem-net-vpntun-${local.region}-${each.key}"
  region                   = local.region
  vpn_gateway              = google_compute_ha_vpn_gateway.onprem.id
  vpn_gateway_interface    = each.value
  peer_gcp_gateway         = local.hub_vpn_gateway
  router                   = google_compute_router.onprem.id
  ike_version              = 2
  shared_secret_wo         = module.secret[0].secret_data
  shared_secret_wo_version = var.shared_secret_version
  labels                   = local.labels
}

resource "google_compute_router_interface" "onprem" {
  for_each = local.tunnels

  project    = local.project_id
  name       = "banorte-onprem-net-if-${local.region}-${each.key}"
  region     = local.region
  router     = google_compute_router.onprem.name
  ip_range   = "${cidrhost(var.bgp_link_cidrs[each.value], 2)}/30"
  vpn_tunnel = google_compute_vpn_tunnel.onprem[each.key].name
}

# Anuncia los rangos del datacenter simulado (no solo la subred) al hub.
resource "google_compute_router_peer" "onprem" {
  for_each = local.tunnels

  project         = local.project_id
  name            = "banorte-onprem-net-bgp-${local.region}-${each.key}"
  region          = local.region
  router          = google_compute_router.onprem.name
  interface       = google_compute_router_interface.onprem[each.key].name
  peer_ip_address = cidrhost(var.bgp_link_cidrs[each.value], 1)
  peer_asn        = var.hub_asn

  advertise_mode = "CUSTOM"

  dynamic "advertised_ip_ranges" {
    for_each = toset(var.onprem_cidrs)
    content {
      range       = advertised_ip_ranges.value
      description = "Datacenter simulado"
    }
  }
}

# VM pequeña para probar ping desde el hub. Sin IP pública y sin cuenta de servicio.
resource "google_compute_instance" "ping" {
  project      = local.project_id
  name         = "banorte-onprem-sim-vm-ping"
  zone         = local.zone
  machine_type = "e2-micro"
  labels       = local.labels

  #checkov:skip=CKV_GCP_38:Demo desechable sin datos: el disco usa el cifrado por defecto de Google, sin CMEK.

  boot_disk {
    initialize_params {
      image = "projects/debian-cloud/global/images/family/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.onprem.id
    # Sin access_config: no tiene IP pública.
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    block-project-ssh-keys = "true"
    enable-oslogin         = "TRUE"
  }

  can_ip_forward      = false
  deletion_protection = false
}

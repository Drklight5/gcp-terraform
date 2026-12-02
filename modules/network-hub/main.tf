locals {
  regions = {
    primary = var.primary_region
    dr      = var.dr_region
  }

  subnet_cidrs_map = {
    primary = var.hub_cidr_primary
    dr      = var.hub_cidr_dr
  }

  common_labels = merge(
    { env = var.environment, managed_by = "terraform" },
    var.labels
  )
}

resource "google_compute_network" "hub" {
  project                         = var.project_id
  name                            = "banorte-${var.environment}-net-vpc"
  auto_create_subnetworks         = false
  delete_default_routes_on_create = true
  #checkov:skip=CKV2_GCP_18:Las políticas de firewall se asocian desde modules/firewall en las raíces de 3-networks.
}

resource "google_compute_subnetwork" "hub" {
  for_each = local.regions

  project                  = var.project_id
  name                     = "banorte-${var.environment}-net-subnet-${each.key}"
  region                   = each.value
  network                  = google_compute_network.hub.id
  ip_cidr_range            = local.subnet_cidrs_map[each.key]
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "hub" {
  for_each = local.regions

  project = var.project_id
  name    = "banorte-${var.environment}-net-router-${each.value}"
  region  = each.value
  network = google_compute_network.hub.id

  bgp {
    asn = var.bgp_asn
  }
}

resource "google_network_connectivity_hub" "hub" {
  count = var.connectivity_mode == "ncc" ? 1 : 0

  project         = var.project_id
  name            = "banorte-${var.environment}-ncc-hub"
  preset_topology = "STAR"
  labels          = local.common_labels
}

resource "google_compute_route" "restricted_apis" {
  project          = var.project_id
  name             = "banorte-${var.environment}-net-route-restricted-apis"
  network          = google_compute_network.hub.id
  dest_range       = "199.36.153.4/30"
  next_hop_gateway = "default-internet-gateway"
  priority         = 1000
}

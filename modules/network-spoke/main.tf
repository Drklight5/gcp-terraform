locals {
  regions = {
    primary = var.primary_region
    dr      = var.dr_region
  }

  common_labels = merge(
    { env = var.environment, managed_by = "terraform" },
    var.labels
  )

  all_spoke_cidrs = concat(
    [
      var.subnet_cidrs.primary,
      var.subnet_cidrs.gke_pods,
      var.subnet_cidrs.gke_services,
      var.subnet_cidrs.gke_nodes,
      var.subnet_cidrs.managed_services,
    ],
    var.subnet_cidrs.dr != null ? [var.subnet_cidrs.dr] : [],
    var.subnet_cidrs.dr_gke_pods != null ? [var.subnet_cidrs.dr_gke_pods] : [],
    var.subnet_cidrs.dr_gke_services != null ? [var.subnet_cidrs.dr_gke_services] : [],
  )

  managed_services_address       = split("/", var.subnet_cidrs.managed_services)[0]
  managed_services_prefix_length = tonumber(split("/", var.subnet_cidrs.managed_services)[1])
}

resource "google_compute_network" "spoke" {
  project                         = var.project_id
  name                            = "banorte-${var.environment}-net-vpc"
  auto_create_subnetworks         = false
  delete_default_routes_on_create = true
  #checkov:skip=CKV2_GCP_18:Las políticas de firewall se asocian desde modules/firewall en las raíces de 3-networks.

  lifecycle {
    precondition {
      condition = length(var.onprem_cidrs) == 0 || alltrue(flatten([
        for lc in local.all_spoke_cidrs : [
          for oc in var.onprem_cidrs : (
            cidrhost(
              "${split("/", lc)[0]}/${min(parseint(split("/", lc)[1], 10), parseint(split("/", oc)[1], 10))}",
              0
              ) != cidrhost(
              "${split("/", oc)[0]}/${min(parseint(split("/", lc)[1], 10), parseint(split("/", oc)[1], 10))}",
              0
            )
          )
        ]
      ]))
      error_message = "Al menos un CIDR de spoke se solapa con onprem_cidrs."
    }
  }
}

# Subred de aplicación (tráfico de app y otros workloads no-GKE).
resource "google_compute_subnetwork" "app" {
  project                  = var.project_id
  name                     = "banorte-${var.environment}-net-subnet-app"
  region                   = var.primary_region
  network                  = google_compute_network.spoke.id
  ip_cidr_range            = var.subnet_cidrs.primary
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Subred de nodos GKE con rangos secundarios para pods y servicios.
resource "google_compute_subnetwork" "gke" {
  project                  = var.project_id
  name                     = "banorte-${var.environment}-net-subnet-gke"
  region                   = var.primary_region
  network                  = google_compute_network.spoke.id
  ip_cidr_range            = var.subnet_cidrs.gke_nodes
  private_ip_google_access = true

  secondary_ip_range {
    range_name    = "gke-pods"
    ip_cidr_range = var.subnet_cidrs.gke_pods
  }

  secondary_ip_range {
    range_name    = "gke-services"
    ip_cidr_range = var.subnet_cidrs.gke_services
  }

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_subnetwork" "dr" {
  count = var.subnet_cidrs.dr != null ? 1 : 0

  project                  = var.project_id
  name                     = "banorte-${var.environment}-net-subnet-dr"
  region                   = var.dr_region
  network                  = google_compute_network.spoke.id
  ip_cidr_range            = var.subnet_cidrs.dr != null ? var.subnet_cidrs.dr : "0.0.0.0/32"
  private_ip_google_access = true

  # Rangos secundarios para el clúster GKE de respaldo (opcionales).
  dynamic "secondary_ip_range" {
    for_each = var.subnet_cidrs.dr_gke_pods != null && var.subnet_cidrs.dr_gke_services != null ? {
      "dr-gke-pods"     = var.subnet_cidrs.dr_gke_pods
      "dr-gke-services" = var.subnet_cidrs.dr_gke_services
    } : {}

    content {
      range_name    = secondary_ip_range.key
      ip_cidr_range = secondary_ip_range.value
    }
  }

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "spoke" {
  for_each = local.regions

  project = var.project_id
  name    = "banorte-${var.environment}-net-router-${each.value}"
  region  = each.value
  network = google_compute_network.spoke.id
}

resource "google_compute_router_nat" "spoke" {
  for_each = local.regions

  project                            = var.project_id
  name                               = "banorte-${var.environment}-net-nat-${each.value}"
  region                             = each.value
  router                             = google_compute_router.spoke[each.key].name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
  min_ports_per_vm                   = var.nat_min_ports_per_vm

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# Ruta a restricted.googleapis.com; requerida aunque delete_default_routes_on_create = true.
resource "google_compute_route" "restricted_apis" {
  project          = var.project_id
  name             = "banorte-${var.environment}-net-route-restricted-apis"
  network          = google_compute_network.spoke.id
  dest_range       = "199.36.153.4/30"
  next_hop_gateway = "default-internet-gateway"
  priority         = 1000
}

# Ruta de salida a Internet: necesaria para que Cloud NAT intercepte el tráfico.
resource "google_compute_route" "internet_egress" {
  count = var.enable_internet_egress ? 1 : 0

  project          = var.project_id
  name             = "banorte-${var.environment}-net-route-internet"
  network          = google_compute_network.spoke.id
  dest_range       = "0.0.0.0/0"
  next_hop_gateway = "default-internet-gateway"
  priority         = 1000
}

# Rango de IPs privadas reservado para Cloud SQL y Memorystore (VPC Peering).
resource "google_compute_global_address" "managed_services" {
  provider      = google-beta
  project       = var.project_id
  name          = "banorte-${var.environment}-net-managed-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  address       = local.managed_services_address
  prefix_length = local.managed_services_prefix_length
  network       = google_compute_network.spoke.id
  labels        = local.common_labels
}

resource "google_service_networking_connection" "managed_services" {
  provider                = google-beta
  network                 = google_compute_network.spoke.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.managed_services.name]
}

resource "google_compute_shared_vpc_host_project" "this" {
  count   = var.enable_shared_vpc_host ? 1 : 0
  project = var.project_id
}

resource "google_network_connectivity_spoke" "hub_spoke" {
  count    = var.connectivity_mode == "ncc" ? 1 : 0
  project  = var.project_id
  name     = "banorte-${var.environment}-net-spoke"
  location = "global"
  hub      = var.hub_ncc_hub_id
  group    = "${var.hub_ncc_hub_id}/groups/edge"
  labels   = local.common_labels

  linked_vpc_network {
    uri                   = google_compute_network.spoke.self_link
    exclude_export_ranges = []
  }
}

resource "google_compute_network_peering" "spoke_to_hub" {
  count        = var.connectivity_mode == "peering" ? 1 : 0
  name         = "banorte-${var.environment}-peering-to-hub"
  network      = google_compute_network.spoke.self_link
  peer_network = var.hub_network_self_link

  import_custom_routes = true
  export_custom_routes = true
}

resource "google_compute_network_peering" "hub_to_spoke" {
  count        = var.connectivity_mode == "peering" ? 1 : 0
  name         = "banorte-${var.environment}-peering-from-hub"
  network      = var.hub_network_self_link
  peer_network = google_compute_network.spoke.self_link

  import_custom_routes = true
  export_custom_routes = true
}

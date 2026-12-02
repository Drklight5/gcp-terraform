mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id       = "banorte-test-project"
  hub_cidr_primary = "10.0.0.0/24"
  hub_cidr_dr      = "10.0.1.0/24"
  labels = {
    env         = "hub"
    app         = "networking"
    owner       = "net-team"
    cost_center = "cc-net"
  }
}

run "hub_modo_ncc" {
  command = plan

  assert {
    condition     = google_compute_network.hub.auto_create_subnetworks == false
    error_message = "La VPC hub no debe crear subredes automáticas."
  }

  assert {
    condition     = google_compute_network.hub.delete_default_routes_on_create == true
    error_message = "La VPC hub debe eliminar la ruta por defecto a Internet."
  }

  assert {
    condition     = length(google_network_connectivity_hub.hub) == 1
    error_message = "En modo ncc debe crearse el hub de NCC."
  }

  assert {
    condition     = alltrue([for s in google_compute_subnetwork.hub : s.log_config[0].flow_sampling == 0.5])
    error_message = "Todas las subredes del hub deben tener VPC Flow Logs activos."
  }
}

run "hub_modo_peering" {
  command = plan

  variables {
    connectivity_mode = "peering"
  }

  assert {
    condition     = length(google_network_connectivity_hub.hub) == 0
    error_message = "En modo peering no debe crearse el hub de NCC."
  }
}

run "ruta_restricted_apis" {
  command = plan

  assert {
    condition     = google_compute_route.restricted_apis.dest_range == "199.36.153.4/30"
    error_message = "Debe existir una ruta a restricted.googleapis.com (199.36.153.4/30)."
  }

  assert {
    condition     = google_compute_route.restricted_apis.next_hop_gateway == "default-internet-gateway"
    error_message = "La ruta a restricted.googleapis.com debe apuntar a default-internet-gateway."
  }
}

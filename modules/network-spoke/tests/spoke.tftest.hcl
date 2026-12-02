mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-test-project"
  environment = "dev"
  subnet_cidrs = {
    primary          = "10.10.0.0/20"
    gke_pods         = "10.10.64.0/18"
    gke_services     = "10.10.32.0/20"
    gke_nodes        = "10.10.16.0/20"
    managed_services = "10.10.240.0/20"
  }
  labels = {
    env         = "dev"
    app         = "networking"
    owner       = "net-team"
    cost_center = "cc-net"
  }
}

run "spoke_modo_ncc" {
  command = plan

  variables {
    hub_ncc_hub_id = "projects/test/locations/global/hubs/hub"
  }

  assert {
    condition     = google_compute_network.spoke.auto_create_subnetworks == false
    error_message = "La VPC spoke no debe crear subredes automáticas."
  }

  assert {
    condition     = google_compute_subnetwork.primary.private_ip_google_access == true
    error_message = "La subred primaria debe tener private_ip_google_access."
  }

  assert {
    condition     = length(google_network_connectivity_spoke.hub_spoke) == 1
    error_message = "En modo ncc debe crearse el spoke NCC."
  }

  assert {
    condition     = length(google_compute_network_peering.spoke_to_hub) == 0
    error_message = "En modo ncc no deben crearse peerings."
  }

  assert {
    condition     = length(google_compute_shared_vpc_host_project.this) == 0
    error_message = "enable_shared_vpc_host está en false por defecto."
  }
}

run "spoke_modo_peering" {
  command = plan

  variables {
    connectivity_mode     = "peering"
    hub_network_self_link = "https://www.googleapis.com/compute/v1/projects/test/global/networks/hub"
  }

  assert {
    condition     = length(google_compute_network_peering.spoke_to_hub) == 1
    error_message = "En modo peering debe crearse el peering spoke→hub."
  }

  assert {
    condition     = length(google_compute_network_peering.hub_to_spoke) == 1
    error_message = "En modo peering debe crearse el peering hub→spoke."
  }

  assert {
    condition     = google_compute_network_peering.spoke_to_hub[0].import_custom_routes == true
    error_message = "El peering debe importar rutas personalizadas."
  }

  assert {
    condition     = length(google_network_connectivity_spoke.hub_spoke) == 0
    error_message = "En modo peering no debe crearse el spoke NCC."
  }
}

run "falla_si_cidr_solapa_con_onprem" {
  command = plan

  variables {
    onprem_cidrs = ["192.168.0.0/16"]
    subnet_cidrs = {
      primary          = "192.168.0.0/24"
      gke_pods         = "192.168.64.0/18"
      gke_services     = "192.168.32.0/20"
      gke_nodes        = "192.168.16.0/20"
      managed_services = "192.168.240.0/20"
    }
  }

  expect_failures = [google_compute_network.spoke]
}

run "sin_ip_publica_en_nat" {
  command = plan

  assert {
    condition     = alltrue([for nat in google_compute_router_nat.spoke : nat.nat_ip_allocate_option == "AUTO_ONLY"])
    error_message = "Cloud NAT no debe usar IPs públicas fijas."
  }
}

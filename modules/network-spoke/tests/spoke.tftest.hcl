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
    condition     = google_compute_subnetwork.app.private_ip_google_access == true
    error_message = "La subred app debe tener private_ip_google_access."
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

run "subred_gke_con_rangos_secundarios" {
  command = plan

  assert {
    condition = length([
      for r in google_compute_subnetwork.gke.secondary_ip_range : r
      if r.range_name == "gke-pods" || r.range_name == "gke-services"
    ]) == 2
    error_message = "La subred GKE debe tener exactamente los rangos secundarios gke-pods y gke-services."
  }

  assert {
    condition     = google_compute_subnetwork.gke.ip_cidr_range == "10.10.16.0/20"
    error_message = "La subred GKE debe usar el CIDR de gke_nodes."
  }

  assert {
    condition     = length(google_compute_subnetwork.app.secondary_ip_range) == 0
    error_message = "La subred app no debe tener rangos secundarios."
  }
}

run "reserva_managed_services" {
  command = plan

  assert {
    condition     = google_compute_global_address.managed_services.address == "10.10.240.0"
    error_message = "La reserva de servicios administrados debe usar la IP de subnet_cidrs.managed_services."
  }

  assert {
    condition     = google_compute_global_address.managed_services.prefix_length == 20
    error_message = "La reserva de servicios administrados debe usar el prefijo de subnet_cidrs.managed_services."
  }

  assert {
    condition     = google_compute_global_address.managed_services.purpose == "VPC_PEERING"
    error_message = "La reserva de servicios administrados debe tener purpose = VPC_PEERING."
  }
}

run "rutas_de_salida" {
  command = plan

  assert {
    condition     = google_compute_route.restricted_apis.dest_range == "199.36.153.4/30"
    error_message = "Debe existir una ruta a restricted.googleapis.com (199.36.153.4/30)."
  }

  assert {
    condition     = length(google_compute_route.internet_egress) == 1
    error_message = "Con enable_internet_egress = true debe crearse la ruta 0.0.0.0/0."
  }

  assert {
    condition     = google_compute_route.internet_egress[0].dest_range == "0.0.0.0/0"
    error_message = "La ruta de salida debe cubrir 0.0.0.0/0."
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

# La política OPA [labels] no exime a google_compute_global_address.
run "rango_de_servicios_administrados_con_etiquetas" {
  command = plan

  variables {
    hub_ncc_hub_id = "projects/test/locations/global/hubs/hub"
  }

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      try(google_compute_global_address.managed_services.labels[k], "") != ""
    ])
    error_message = "google_compute_global_address.managed_services debe llevar env, app, owner, cost_center y managed_by."
  }
}

run "subred_dr_con_rangos_para_gke" {
  command = plan

  variables {
    hub_ncc_hub_id = "projects/test/locations/global/hubs/hub"
    subnet_cidrs = {
      primary          = "10.10.0.0/20"
      dr               = "10.10.128.0/20"
      dr_gke_services  = "10.10.160.0/22"
      dr_gke_pods      = "10.10.192.0/20"
      gke_pods         = "10.10.64.0/18"
      gke_services     = "10.10.32.0/20"
      gke_nodes        = "10.10.16.0/20"
      managed_services = "10.10.240.0/20"
    }
  }

  assert {
    condition     = toset([for r in google_compute_subnetwork.dr[0].secondary_ip_range : r.range_name]) == toset(["dr-gke-pods", "dr-gke-services"])
    error_message = "La subred DR debe tener los rangos dr-gke-pods y dr-gke-services."
  }

  assert {
    condition     = output.dr_gke_secondary_ranges.pods == "dr-gke-pods"
    error_message = "La salida debe nombrar los rangos secundarios de DR."
  }
}

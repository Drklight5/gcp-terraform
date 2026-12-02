# mock_provider no admite recursos efímeros (Terraform 1.16), así que el módulo que
# lee el secreto se sustituye con override_module. Con eso el proveedor google no
# abre ningún secreto y basta un token falso: el plan no llama a la API.
provider "google" {
  project      = "banorte-test-project"
  access_token = "token-falso"
}
mock_provider "google-beta" {}

override_module {
  target = module.secret
  outputs = {
    secret_data = "secreto-de-prueba"
  }
}

variables {
  project_id       = "banorte-test-project"
  network          = "projects/banorte-test-project/global/networks/banorte-hub-net-vpc"
  router_id        = "projects/banorte-test-project/regions/us-central1/routers/banorte-hub-net-router-us-central1"
  gcp_ranges       = ["10.0.0.0/24", "10.10.0.0/16"]
  peer_asn         = 64513
  peer_gcp_gateway = "projects/banorte-test-project/regions/us-central1/vpnGateways/onprem"
  shared_secret_id = "projects/banorte-test-project/secrets/banorte-common-sec-vpn-shared-secret"
  ncc_hub_id       = "projects/banorte-test-project/locations/global/hubs/banorte-hub-ncc-hub"
  labels = {
    env         = "hub"
    app         = "networking"
    owner       = "net-team"
    cost_center = "cc-net"
  }
}

run "tuneles_y_secreto_efimero" {
  command = plan

  assert {
    condition     = length(google_compute_vpn_tunnel.this) == 2
    error_message = "Debe haber dos túneles HA VPN."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.this : tostring(t.shared_secret_wo_version) == "1"])
    error_message = "Los túneles deben recibir la versión del secreto en shared_secret_wo_version."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.this : t.shared_secret == null])
    error_message = "No debe usarse shared_secret: el valor quedaría en el estado."
  }

  assert {
    condition     = toset([for t in google_compute_vpn_tunnel.this : t.vpn_gateway_interface]) == toset([0, 1])
    error_message = "Cada túnel debe usar una interfaz distinta del gateway."
  }
}

run "bgp_anuncia_rangos_personalizados" {
  command = plan

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : p.advertise_mode == "CUSTOM"])
    error_message = "Los peers BGP deben anunciar en modo CUSTOM."
  }

  assert {
    condition     = toset(output.advertised_ranges) == toset(["10.0.0.0/24", "10.10.0.0/16", "35.199.192.0/19", "199.36.153.4/30"])
    error_message = "Deben anunciarse los rangos de GCP, 35.199.192.0/19 y 199.36.153.4/30."
  }

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : length(p.advertised_ip_ranges) == 4])
    error_message = "Cada peer debe anunciar los cuatro rangos."
  }

  assert {
    condition     = output.bgp_sessions["banorte-hub-net-bgp-us-central1-0"].router_ip == "169.254.0.1" && output.bgp_sessions["banorte-hub-net-bgp-us-central1-1"].peer_ip == "169.254.1.2"
    error_message = "Cloud Router toma la primera IP del /30 y el datacenter la segunda."
  }

  assert {
    condition     = alltrue([for p in google_compute_router_peer.this : p.router == "banorte-hub-net-router-us-central1" && p.region == "us-central1"])
    error_message = "Los peers deben salir del Cloud Router recibido en router_id."
  }
}

run "radio_hibrido_en_center" {
  command = plan

  assert {
    condition     = length(google_network_connectivity_spoke.hybrid) == 1
    error_message = "En modo ncc debe crearse el radio híbrido."
  }

  assert {
    condition     = google_network_connectivity_spoke.hybrid[0].group == "projects/banorte-test-project/locations/global/hubs/banorte-hub-ncc-hub/groups/center"
    error_message = "El radio híbrido debe ir en el grupo center."
  }

  assert {
    condition     = google_network_connectivity_spoke.hybrid[0].location == "us-central1"
    error_message = "El radio híbrido es regional: debe estar en la región de los túneles."
  }
}

run "modo_peering_sin_radio" {
  command = plan

  variables {
    connectivity_mode = "peering"
    ncc_hub_id        = ""
  }

  assert {
    condition     = length(google_network_connectivity_spoke.hybrid) == 0
    error_message = "En modo peering no debe crearse el radio híbrido."
  }

  assert {
    condition     = output.ncc_spoke_id == ""
    error_message = "ncc_spoke_id debe estar vacío en modo peering."
  }
}

run "gateway_externo" {
  command = plan

  variables {
    peer_gcp_gateway  = null
    peer_external_ips = ["203.0.113.10", "203.0.113.11"]
  }

  assert {
    condition     = google_compute_external_vpn_gateway.peer[0].redundancy_type == "TWO_IPS_REDUNDANCY"
    error_message = "Con dos IPs debe usarse TWO_IPS_REDUNDANCY."
  }

  assert {
    condition     = google_compute_vpn_tunnel.this["1"].peer_external_gateway_interface == 1
    error_message = "El túnel 1 debe apuntar a la interfaz 1 del gateway externo."
  }
}

run "gateway_externo_una_ip" {
  command = plan

  variables {
    peer_gcp_gateway  = null
    peer_external_ips = ["203.0.113.10"]
  }

  assert {
    condition     = google_compute_external_vpn_gateway.peer[0].redundancy_type == "SINGLE_IP_INTERNALLY_REDUNDANT"
    error_message = "Con una IP debe usarse SINGLE_IP_INTERNALLY_REDUNDANT."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.this : t.peer_external_gateway_interface == 0])
    error_message = "Con una IP ambos túneles usan la interfaz 0."
  }
}

run "router_id_invalido" {
  command = plan

  variables {
    router_id = "banorte-hub-net-router-us-central1"
  }

  expect_failures = [var.router_id]
}

run "region_no_permitida" {
  command = plan

  variables {
    router_id = "projects/banorte-test-project/regions/europe-west1/routers/r"
  }

  expect_failures = [var.router_id]
}

run "sin_peer" {
  command = plan

  variables {
    peer_gcp_gateway = null
  }

  expect_failures = [var.peer_external_ips]
}

run "dos_peers" {
  command = plan

  variables {
    peer_external_ips = ["203.0.113.10"]
  }

  expect_failures = [var.peer_external_ips]
}

run "ncc_sin_hub" {
  command = plan

  variables {
    ncc_hub_id = ""
  }

  expect_failures = [var.ncc_hub_id]
}

run "asn_publico" {
  command = plan

  variables {
    peer_asn = 15169
  }

  expect_failures = [var.peer_asn]
}

# La política OPA (policies/labels.rego) exige env, app, owner, cost_center y
# managed_by en todo recurso que acepte etiquetas.
run "etiquetas_en_todos_los_recursos" {
  command = plan

  variables {
    peer_gcp_gateway  = null
    peer_external_ips = ["203.0.113.10", "203.0.113.11"]
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_compute_ha_vpn_gateway.this.labels[k], "") != ""])
    error_message = "El gateway HA VPN debe llevar las cinco etiquetas."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_compute_external_vpn_gateway.peer[0].labels[k], "") != ""])
    error_message = "El gateway externo debe llevar las cinco etiquetas."
  }

  assert {
    condition = alltrue([
      for t in google_compute_vpn_tunnel.this :
      alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(t.labels[k], "") != ""])
    ])
    error_message = "Los túneles deben llevar las cinco etiquetas."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_network_connectivity_spoke.hybrid[0].labels[k], "") != ""])
    error_message = "El radio híbrido debe llevar las cinco etiquetas."
  }

  assert {
    condition     = google_compute_ha_vpn_gateway.this.labels["managed_by"] == "terraform" && google_compute_ha_vpn_gateway.this.labels["cost_center"] == "cc-net"
    error_message = "managed_by debe ser terraform y las etiquetas recibidas deben conservarse."
  }
}

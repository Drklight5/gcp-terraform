# Las lecturas de otras etapas se sustituyen con override_data y el recurso
# efímero que lee la llave de la VPN (módulo anidado) con override_module.
# mock_provider no admite recursos efímeros (Terraform 1.16): el proveedor google
# lleva un token falso porque el plan no llama a la API, y por eso los valores que
# calcula GCP (IDs, self-links) no se conocen en el plan. Las pruebas miran lo que
# la raíz decide; el detalle de cada módulo lo cubren sus propias pruebas.
provider "google" {
  project      = "banorte-test-project"
  access_token = "token-falso"
}

mock_provider "google-beta" {}

override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      project_ids = {
        common_net_hub = "banorte-test-project"
      }
      tag_value_ids = {
        web   = "tagValues/1001"
        app   = "tagValues/1002"
        db    = "tagValues/1003"
        admin = "tagValues/1004"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.security
  values = {
    outputs = {
      secret_ids = {
        "vpn-shared-secret" = "projects/banorte-test-project/secrets/banorte-common-sec-vpn-shared-secret"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.onprem_sim
  values = {
    outputs = {
      vpn_gateway_self_link    = "https://www.googleapis.com/compute/v1/projects/banorte-test-project/regions/us-central1/vpnGateways/banorte-onprem-net-vpngw-us-central1"
      dns_inbound_forwarder_ip = "192.168.0.2"
    }
  }
}

override_data {
  target = data.terraform_remote_state.envs
  values = {
    outputs = {
      network_self_link = "https://www.googleapis.com/compute/v1/projects/banorte-test-project/global/networks/banorte-dev-net-vpc"
    }
  }
}

override_module {
  target = module.hybrid[0].module.secret
  outputs = {
    secret_data = "secreto-de-prueba"
  }
}

variables {
  org_id          = "123456789012"
  seed_project_id = "banorte-seed-test"
  state_bucket    = "bucket-de-prueba"
}

run "primera_pasada_solo_hub_y_politica" {
  command = plan

  variables {
    connect_onprem_sim = false
    dns_envs           = []
  }

  assert {
    condition     = length(module.hybrid) == 0 && length(module.dns) == 0
    error_message = "Sin connect_onprem_sim solo debe haber el hub y la política jerárquica."
  }

  assert {
    condition = (
      output.vpn_gateway_self_link == null &&
      length(output.tunnel_names) == 0 &&
      output.forwarding_zone_name == null &&
      output.onprem_gateway == null &&
      output.onprem_dns_ip == null
    )
    error_message = "Sin connect_onprem_sim las salidas de la VPN y del DNS deben estar vacías."
  }

  assert {
    condition     = length(data.terraform_remote_state.onprem_sim) == 0 && length(data.terraform_remote_state.envs) == 0
    error_message = "Sin connect_onprem_sim no debe leerse el estado de onprem-sim ni de los entornos."
  }

  assert {
    condition     = output.project_id == "banorte-test-project"
    error_message = "El proyecto debe salir de project_ids[\"common_net_hub\"] de 1-org."
  }
}

run "plan_ip_y_asn_por_defecto" {
  command = plan

  assert {
    condition = (
      var.subnet_cidrs.primary == "10.0.0.0/24" &&
      var.subnet_cidrs.dr == "10.0.1.0/24" &&
      var.hub_cidr == "10.0.0.0/16" &&
      var.bgp_asn == 64514 &&
      var.onprem_asn == 64513 &&
      var.connectivity_mode == "ncc"
    )
    error_message = "Por defecto: 10.0.0.0/24 y 10.0.1.0/24 dentro de 10.0.0.0/16, ASN 64514 (hub) y 64513 (datacenter), ncc."
  }
}

run "segunda_pasada_vpn_y_dns" {
  command = plan

  variables {
    connect_onprem_sim = true
    dns_envs           = []
  }

  assert {
    condition     = length(module.hybrid) == 1 && length(module.dns) == 1
    error_message = "Con connect_onprem_sim debe haber VPN y DNS."
  }

  assert {
    condition     = output.onprem_gateway == "https://www.googleapis.com/compute/v1/projects/banorte-test-project/regions/us-central1/vpnGateways/banorte-onprem-net-vpngw-us-central1"
    error_message = "El peer debe ser el gateway que publica onprem-sim."
  }

  assert {
    condition = toset(output.advertised_ranges) == toset([
      "10.0.0.0/16", "10.10.0.0/16", "10.20.0.0/16", "10.30.0.0/16", "35.199.192.0/19", "199.36.153.4/30"
    ])
    error_message = "Debe anunciar el hub, los tres entornos, el DNS de Google y restricted.googleapis.com."
  }

  assert {
    condition     = output.onprem_dns_ip == "192.168.0.2" && output.forwarding_zone_name == "banorte-hub-dns-fwd-corp-local"
    error_message = "corp.local debe reenviarse a la IP que publica onprem-sim."
  }

  assert {
    condition     = length(output.env_zone_names) == 0
    error_message = "Sin dns_envs no debe haber zonas de entorno."
  }
}

run "tercera_pasada_zonas_de_entorno" {
  command = plan

  variables {
    connect_onprem_sim = true
    dns_envs           = ["dev"]
  }

  assert {
    condition     = keys(output.env_zone_names) == ["dev"] && output.env_zone_names["dev"] == "banorte-dev-dns-private"
    error_message = "Con dns_envs = [dev] debe haber la zona privada de dev."
  }
}

run "dns_ip_manual_si_onprem_sim_no_la_publica" {
  command = plan

  variables {
    connect_onprem_sim = true
    onprem_dns_ip      = "192.168.0.9"
  }

  override_data {
    target = data.terraform_remote_state.onprem_sim
    values = {
      outputs = {
        vpn_gateway_self_link    = "https://www.googleapis.com/compute/v1/projects/banorte-test-project/regions/us-central1/vpnGateways/banorte-onprem-net-vpngw-us-central1"
        dns_inbound_forwarder_ip = null
      }
    }
  }

  assert {
    condition     = output.onprem_dns_ip == "192.168.0.9"
    error_message = "Sin IP publicada debe usarse onprem_dns_ip."
  }
}

run "modo_peering_sin_hub_ncc" {
  command = plan

  variables {
    connectivity_mode = "peering"
  }

  assert {
    condition     = output.ncc_hub_id == "" && length(module.hub.router_ids) == 2
    error_message = "Con peering no debe crearse el hub NCC."
  }
}

run "labels_sin_cost_center" {
  command = plan

  variables {
    labels = {
      app   = "demo"
      owner = "equipo-redes"
    }
  }

  expect_failures = [var.labels]
}

run "region_no_permitida" {
  command = plan

  variables {
    primary_region = "europe-west1"
  }

  expect_failures = [var.primary_region]
}

run "asn_igual_al_del_datacenter" {
  command = plan

  variables {
    onprem_asn = 64514
  }

  expect_failures = [var.onprem_asn]
}

run "dns_envs_sin_vpn" {
  command = plan

  variables {
    connect_onprem_sim = false
    dns_envs           = ["dev"]
  }

  expect_failures = [var.dns_envs]
}

run "connect_sin_gateway_de_onprem_sim" {
  command = plan

  variables {
    connect_onprem_sim = true
  }

  override_data {
    target = data.terraform_remote_state.onprem_sim
    values = {
      outputs = {
        vpn_gateway_self_link    = null
        dns_inbound_forwarder_ip = null
      }
    }
  }

  expect_failures = [terraform_data.onprem_sim_ready]
}

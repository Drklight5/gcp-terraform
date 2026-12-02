# mock_provider no admite recursos efímeros (Terraform 1.16): el módulo que lee el
# secreto se sustituye con override_module y el proveedor lleva un token falso,
# porque el plan no llama a la API.
provider "google" {
  project      = "banorte-test-project"
  access_token = "token-falso"
}

override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      project_ids = {
        common_net_hub = "banorte-test-project"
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

override_module {
  target = module.secret
  outputs = {
    secret_data = "secreto-de-prueba"
  }
}

variables {
  state_bucket = "bucket-de-prueba"
}

run "red_y_vm_sin_tuneles" {
  command = plan

  variables {
    create_tunnels = false
  }

  assert {
    condition     = google_compute_network.onprem.auto_create_subnetworks == false && google_compute_subnetwork.onprem.ip_cidr_range == "192.168.0.0/24"
    error_message = "La VPC debe tener una subred manual dentro de 192.168.0.0/16."
  }

  assert {
    condition     = google_compute_network.onprem.project == "banorte-test-project"
    error_message = "El proyecto debe salir de project_ids[\"common_net_hub\"] de 1-org."
  }

  assert {
    condition     = google_compute_network.onprem.name == "banorte-onprem-net-vpc"
    error_message = "El nombre debe seguir banorte-<entorno>-<dominio>-<recurso>."
  }

  assert {
    condition     = length(google_compute_vpn_tunnel.onprem) == 0 && length(google_compute_router_peer.onprem) == 0
    error_message = "Con create_tunnels = false no debe haber túneles ni sesiones BGP."
  }

  assert {
    condition     = google_compute_ha_vpn_gateway.onprem.name == "banorte-onprem-net-vpngw-us-central1"
    error_message = "El gateway HA VPN se crea siempre."
  }
}

run "vm_sin_ip_publica_ni_cuenta_de_servicio" {
  command = plan

  assert {
    condition     = length(google_compute_instance.ping.network_interface[0].access_config) == 0
    error_message = "La VM no debe tener IP pública."
  }

  assert {
    condition     = length(google_compute_instance.ping.service_account) == 0
    error_message = "La VM no debe tener cuenta de servicio adjunta."
  }

  assert {
    condition = (
      google_compute_instance.ping.shielded_instance_config[0].enable_secure_boot &&
      google_compute_instance.ping.shielded_instance_config[0].enable_vtpm &&
      google_compute_instance.ping.shielded_instance_config[0].enable_integrity_monitoring
    )
    error_message = "La VM debe ser Shielded VM."
  }

  assert {
    condition     = toset(google_compute_firewall.icmp.source_ranges) == toset(["10.0.0.0/8"]) && toset([for a in google_compute_firewall.icmp.allow : a.protocol]) == toset(["icmp"])
    error_message = "Solo debe entrar ICMP desde los rangos de GCP."
  }
}

run "dns_corp_local" {
  command = plan

  assert {
    condition     = google_dns_managed_zone.corp.dns_name == "corp.local." && google_dns_managed_zone.corp.visibility == "private"
    error_message = "Debe existir la zona privada corp.local."
  }

  assert {
    condition     = google_dns_policy.inbound.enable_inbound_forwarding == true
    error_message = "El reenvío entrante permite que el hub consulte corp.local por la VPN."
  }

  # Cloud DNS rechaza cloud_logging_config en zonas privadas (dns.tf no lo declara); las consultas se registran en la política.
  assert {
    condition     = google_dns_policy.inbound.enable_logging == true
    error_message = "Las consultas de la zona privada se registran en la política de DNS, no en la zona."
  }
}

# La IP sale de un data source que depende de la política de reenvío: con la
# política por crear se lee durante el apply, así que su valor no se conoce en el
# plan. Aquí se comprueba lo que sí se conoce: qué direcciones se consultan.
run "consulta_ip_del_reenvio_entrante" {
  command = plan

  assert {
    condition     = data.google_compute_addresses.dns_forwarder.filter == "purpose = \"DNS_RESOLVER\""
    error_message = "Debe filtrar las direcciones con purpose = DNS_RESOLVER."
  }

  assert {
    condition     = data.google_compute_addresses.dns_forwarder.region == "us-central1" && data.google_compute_addresses.dns_forwarder.project == "banorte-test-project"
    error_message = "Debe buscar en la región y el proyecto de la VPC simulada."
  }
}

run "tuneles_y_bgp" {
  command = plan

  variables {
    create_tunnels = true
  }

  assert {
    condition     = length(google_compute_vpn_tunnel.onprem) == 2
    error_message = "Con create_tunnels = true debe haber dos túneles."
  }

  assert {
    condition = alltrue([
      for t in google_compute_vpn_tunnel.onprem :
      t.peer_gcp_gateway == "https://www.googleapis.com/compute/v1/projects/banorte-test-project/regions/us-central1/vpnGateways/banorte-hub-net-vpngw-us-central1"
    ])
    error_message = "Los túneles deben apuntar al gateway del hub."
  }

  assert {
    condition     = alltrue([for t in google_compute_vpn_tunnel.onprem : tostring(t.shared_secret_wo_version) == "1" && t.shared_secret == null])
    error_message = "La llave debe pasar por shared_secret_wo, no por shared_secret."
  }

  assert {
    condition = (
      google_compute_router_peer.onprem["0"].peer_ip_address == "169.254.0.1" &&
      google_compute_router_interface.onprem["0"].ip_range == "169.254.0.2/30" &&
      google_compute_router_peer.onprem["1"].peer_ip_address == "169.254.1.1"
    )
    error_message = "El hub toma la primera IP del /30 y este lado la segunda."
  }

  assert {
    condition = alltrue([
      for p in google_compute_router_peer.onprem :
      p.advertise_mode == "CUSTOM" && toset([for r in p.advertised_ip_ranges : r.range]) == toset(["192.168.0.0/16"]) && p.peer_asn == 64514
    ])
    error_message = "Cada sesión debe anunciar 192.168.0.0/16 en modo CUSTOM hacia el ASN del hub."
  }
}

run "region_no_permitida" {
  command = plan

  variables {
    primary_region = "europe-west1"
  }

  expect_failures = [var.primary_region]
}

run "asn_invalido" {
  command = plan

  variables {
    onprem_asn = 15169
  }

  expect_failures = [var.onprem_asn]
}

run "asn_igual_al_del_hub" {
  command = plan

  variables {
    onprem_asn = 64514
  }

  expect_failures = [var.hub_asn]
}

run "asn_distintos_por_defecto" {
  command = plan

  assert {
    condition     = var.onprem_asn != var.hub_asn && var.onprem_asn == 64513 && var.hub_asn == 64514
    error_message = "Por defecto el datacenter usa 64513 y el hub 64514."
  }
}

# La política OPA (policies/labels.rego) rechaza los recursos sin env, app, owner,
# cost_center y managed_by = "terraform". Aquí se comprueba, con las etiquetas por
# defecto, que todos los recursos de la raíz que las aceptan las llevan.
run "etiquetas_obligatorias" {
  command = plan

  variables {
    create_tunnels = true
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_compute_ha_vpn_gateway.onprem.labels[k], "") != ""])
    error_message = "google_compute_ha_vpn_gateway.onprem debe llevar env, app, owner, cost_center y managed_by."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_compute_instance.ping.labels[k], "") != ""])
    error_message = "google_compute_instance.ping debe llevar env, app, owner, cost_center y managed_by."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_dns_managed_zone.corp.labels[k], "") != ""])
    error_message = "google_dns_managed_zone.corp debe llevar env, app, owner, cost_center y managed_by."
  }

  assert {
    condition = alltrue([
      for t in google_compute_vpn_tunnel.onprem :
      alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(t.labels[k], "") != ""])
    ])
    error_message = "Los túneles VPN deben llevar env, app, owner, cost_center y managed_by."
  }

  assert {
    condition = (
      google_compute_instance.ping.labels["env"] == "common" &&
      google_compute_instance.ping.labels["managed_by"] == "terraform" &&
      google_compute_instance.ping.labels["app"] == "landing-zone" &&
      google_compute_instance.ping.labels["owner"] == "equipo-plataforma" &&
      google_compute_instance.ping.labels["cost_center"] == "0000"
    )
    error_message = "Con los valores por defecto: env = common, managed_by = terraform y app, owner y cost_center de la variable."
  }
}

run "etiquetas_propias_no_pisan_las_fijas" {
  command = plan

  variables {
    labels = {
      app         = "demo"
      owner       = "equipo-redes"
      cost_center = "1234"
      env         = "dev"
      managed_by  = "manual"
    }
  }

  assert {
    condition     = google_dns_managed_zone.corp.labels["env"] == "common" && google_dns_managed_zone.corp.labels["managed_by"] == "terraform" && google_dns_managed_zone.corp.labels["cost_center"] == "1234"
    error_message = "env y managed_by se fijan en la raíz; app, owner y cost_center vienen de labels."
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

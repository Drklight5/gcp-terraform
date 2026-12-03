mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id     = "banorte-test-project"
  hub_network_id = "projects/banorte-test-project/global/networks/banorte-hub-net-vpc"
  env_network_ids = {
    dev  = "projects/banorte-test-project/global/networks/banorte-dev-net-vpc"
    qa   = "projects/banorte-test-project/global/networks/banorte-qa-net-vpc"
    prod = "projects/banorte-test-project/global/networks/banorte-prod-net-vpc"
  }
  onprem_dns_ip = "192.168.0.10"
  labels = {
    env         = "hub"
    app         = "networking"
    owner       = "net-team"
    cost_center = "cc-net"
  }
}

run "zonas_privadas_por_entorno" {
  command = plan

  assert {
    condition = (
      google_dns_managed_zone.env["dev"].dns_name == "dev.banorte.internal." &&
      google_dns_managed_zone.env["qa"].dns_name == "qa.banorte.internal." &&
      google_dns_managed_zone.env["prod"].dns_name == "prod.banorte.internal."
    )
    error_message = "Cada entorno debe tener su zona <entorno>.banorte.internal."
  }

  assert {
    condition = alltrue([
      for e, z in google_dns_managed_zone.env :
      z.visibility == "private" && toset([for n in z.private_visibility_config[0].networks : n.network_url]) == toset([var.env_network_ids[e]])
    ])
    error_message = "Cada zona de entorno debe ser privada y visible solo en la VPC de su entorno."
  }

  assert {
    condition     = google_dns_managed_zone.env["dev"].name == "banorte-dev-dns-private"
    error_message = "El nombre debe seguir banorte-<entorno>-<dominio>-<recurso>."
  }
}

run "reenvio_a_onprem" {
  command = plan

  assert {
    condition     = google_dns_managed_zone.onprem_forwarding.dns_name == "corp.local."
    error_message = "La zona de reenvío debe ser corp.local."
  }

  assert {
    condition     = toset([for n in google_dns_managed_zone.onprem_forwarding.forwarding_config[0].target_name_servers : n.ipv4_address]) == toset(["192.168.0.10"])
    error_message = "La zona de reenvío debe apuntar a la IP del DNS on-premises."
  }

  assert {
    condition     = toset([for n in google_dns_managed_zone.onprem_forwarding.private_visibility_config[0].networks : n.network_url]) == toset([var.hub_network_id])
    error_message = "La zona de reenvío debe vivir en la VPC hub."
  }
}

run "peering_de_cada_entorno_al_hub" {
  command = plan

  assert {
    condition     = length(google_dns_managed_zone.peering) == 12
    error_message = "Debe haber una zona de peering por entorno y dominio (3 entornos x corp.local, googleapis.com, gcr.io y pkg.dev)."
  }

  assert {
    condition = alltrue([
      for z in google_dns_managed_zone.peering :
      alltrue([for n in z.peering_config[0].target_network : n.network_url == var.hub_network_id])
    ])
    error_message = "Todas las zonas de peering deben apuntar a la VPC hub."
  }

  assert {
    condition = alltrue([
      for k, z in google_dns_managed_zone.peering :
      toset([for n in z.private_visibility_config[0].networks : n.network_url]) == toset([var.env_network_ids[split("/", k)[0]]])
    ])
    error_message = "Cada zona de peering debe estar en la VPC de su entorno."
  }

  assert {
    condition     = toset([for z in google_dns_managed_zone.peering : z.dns_name]) == toset(["corp.local.", "googleapis.com.", "gcr.io.", "pkg.dev."])
    error_message = "Los entornos solo hacen peering de corp.local, googleapis.com, gcr.io y pkg.dev."
  }
}

run "googleapis_a_restricted" {
  command = plan

  assert {
    condition     = google_dns_managed_zone.googleapis.dns_name == "googleapis.com." && google_dns_managed_zone.googleapis.visibility == "private"
    error_message = "Debe existir una zona privada googleapis.com."
  }

  assert {
    condition     = google_dns_record_set.googleapis_wildcard.name == "*.googleapis.com." && google_dns_record_set.googleapis_wildcard.type == "CNAME" && google_dns_record_set.googleapis_wildcard.rrdatas == tolist(["restricted.googleapis.com."])
    error_message = "*.googleapis.com debe ser un CNAME a restricted.googleapis.com."
  }

  assert {
    condition     = toset(google_dns_record_set.restricted_a.rrdatas) == toset(["199.36.153.4", "199.36.153.5", "199.36.153.6", "199.36.153.7"])
    error_message = "restricted.googleapis.com debe resolver al rango 199.36.153.4/30."
  }
}

# GKE baja sus imágenes de gcr.io y pkg.dev: sin estas zonas salen por IPs públicas de Google y
# la política de red las niega.
run "registros_a_restricted" {
  command = plan

  assert {
    condition     = toset([for z in google_dns_managed_zone.registries : z.dns_name]) == toset(["gcr.io.", "pkg.dev."]) && alltrue([for z in google_dns_managed_zone.registries : z.visibility == "private"])
    error_message = "Deben existir zonas privadas gcr.io y pkg.dev en el hub."
  }

  assert {
    condition     = alltrue([for k, r in google_dns_record_set.registries_wildcard : r.type == "CNAME" && r.rrdatas == tolist([google_dns_managed_zone.registries[k].dns_name])]) && toset([for r in google_dns_record_set.registries_wildcard : r.name]) == toset(["*.gcr.io.", "*.pkg.dev."])
    error_message = "*.gcr.io y *.pkg.dev deben ser CNAME al dominio, que resuelve a restricted.googleapis.com."
  }

  assert {
    condition     = alltrue([for r in google_dns_record_set.registries_a : toset(r.rrdatas) == toset(["199.36.153.4", "199.36.153.5", "199.36.153.6", "199.36.153.7"])])
    error_message = "gcr.io y pkg.dev deben resolver al rango 199.36.153.4/30."
  }
}

run "solo_un_entorno" {
  command = plan

  variables {
    env_network_ids = {
      dev = "projects/banorte-test-project/global/networks/banorte-dev-net-vpc"
    }
  }

  assert {
    condition     = length(google_dns_managed_zone.env) == 1 && length(google_dns_managed_zone.peering) == 4
    error_message = "Con un solo entorno debe haber una zona privada y cuatro de peering."
  }
}

run "entorno_invalido" {
  command = plan

  variables {
    env_network_ids = {
      staging = "projects/banorte-test-project/global/networks/banorte-staging-net-vpc"
    }
  }

  expect_failures = [var.env_network_ids]
}

run "ip_dns_invalida" {
  command = plan

  variables {
    onprem_dns_ip = "dns.corp.local"
  }

  expect_failures = [var.onprem_dns_ip]
}

run "ip_restricted_fuera_de_rango" {
  command = plan

  variables {
    restricted_googleapis_ips = ["8.8.8.8"]
  }

  expect_failures = [var.restricted_googleapis_ips]
}

# La política OPA (policies/labels.rego) exige env, app, owner, cost_center y
# managed_by en todo recurso que acepte etiquetas.
run "etiquetas_en_todas_las_zonas" {
  command = plan

  assert {
    condition = alltrue([
      for z in concat(
        values(google_dns_managed_zone.env),
        values(google_dns_managed_zone.peering),
        concat([google_dns_managed_zone.onprem_forwarding, google_dns_managed_zone.googleapis], values(google_dns_managed_zone.registries))
      ) : alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(z.labels[k], "") != ""])
    ])
    error_message = "Todas las zonas deben llevar env, app, owner, cost_center y managed_by."
  }

  assert {
    condition     = google_dns_managed_zone.env["qa"].labels["env"] == "qa" && google_dns_managed_zone.env["qa"].labels["managed_by"] == "terraform"
    error_message = "La zona de cada entorno lleva el env de su entorno y managed_by = terraform."
  }
}

# Cloud DNS rechaza cloud_logging_config en zonas privadas ("Logging may only be
# enabled for PUBLIC ManagedZones"): el error solo saldría en el apply.
run "zonas_privadas_sin_cloud_logging_config" {
  command = plan

  assert {
    condition = alltrue([
      for z in concat(
        values(google_dns_managed_zone.env),
        values(google_dns_managed_zone.peering),
        concat([google_dns_managed_zone.onprem_forwarding, google_dns_managed_zone.googleapis], values(google_dns_managed_zone.registries))
      ) : z.visibility == "private" && length(z.cloud_logging_config) == 0
    ])
    error_message = "Las zonas privadas no admiten cloud_logging_config: Cloud DNS lo rechaza al aplicar."
  }
}

# Antes de que existan los entornos solo se crean las zonas del hub.
run "sin_entornos_solo_zonas_del_hub" {
  command = plan

  variables {
    env_network_ids = {}
  }

  assert {
    condition = (
      length(google_dns_managed_zone.env) == 0 &&
      length(google_dns_managed_zone.peering) == 0 &&
      google_dns_managed_zone.onprem_forwarding.dns_name == "corp.local." &&
      google_dns_managed_zone.googleapis.dns_name == "googleapis.com."
    )
    error_message = "Sin entornos debe haber solo la zona de reenvío y la de googleapis.com."
  }
}

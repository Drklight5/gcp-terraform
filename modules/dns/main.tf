locals {
  common_labels = merge(
    { env = var.environment, managed_by = "terraform" },
    var.labels
  )

  # Dominios que cada entorno resuelve en el hub. Los nombres de zona no admiten
  # puntos: se sustituyen por guiones.
  onprem_zone_slug = replace(var.onprem_domain, ".", "-")

  # Registros de contenedores: GKE y Cloud Run bajan imágenes de gcr.io y pkg.dev (Artifact
  # Registry). Sin estas zonas resuelven a IPs públicas de Google y la política de red, que
  # solo permite salir a restricted.googleapis.com, las niega: los nodos de GKE no arrancan.
  registry_domains = {
    "gcr-io"  = "gcr.io."
    "pkg-dev" = "pkg.dev."
  }

  peering_domains = merge(
    {
      (local.onprem_zone_slug) = "${var.onprem_domain}."
      googleapis               = "googleapis.com."
    },
    local.registry_domains,
  )

  # Una zona de peering por entorno y dominio.
  peering_zones = {
    for pair in setproduct(keys(var.env_network_ids), keys(local.peering_domains)) :
    "${pair[0]}/${pair[1]}" => {
      env      = pair[0]
      slug     = pair[1]
      dns_name = local.peering_domains[pair[1]]
    }
  }
}

# Zona privada de cada entorno, visible solo en su VPC.
resource "google_dns_managed_zone" "env" {
  for_each = var.env_network_ids

  project     = var.project_id
  name        = "banorte-${each.key}-dns-private"
  dns_name    = "${each.key}.${var.internal_domain}."
  description = "Zona privada del entorno ${each.key}."
  visibility  = "private"
  labels      = merge(local.common_labels, { env = each.key })

  private_visibility_config {
    networks {
      network_url = each.value
    }
  }
}

# Reenvío de corp.local al DNS del datacenter. Vive en el hub y los entornos
# llegan a ella por peering. El tráfico sale por las rutas de la VPC (VPN).
resource "google_dns_managed_zone" "onprem_forwarding" {
  project     = var.project_id
  name        = "banorte-${var.environment}-dns-fwd-${local.onprem_zone_slug}"
  dns_name    = "${var.onprem_domain}."
  description = "Reenvío de ${var.onprem_domain} al DNS on-premises."
  visibility  = "private"
  labels      = local.common_labels

  private_visibility_config {
    networks {
      network_url = var.hub_network_id
    }
  }

  forwarding_config {
    target_name_servers {
      ipv4_address    = var.onprem_dns_ip
      forwarding_path = "private"
    }
  }
}

# googleapis.com privada: *.googleapis.com resuelve a restricted.googleapis.com
# (199.36.153.4/30). Vive en el hub y los entornos llegan a ella por peering.
resource "google_dns_managed_zone" "googleapis" {
  project     = var.project_id
  name        = "banorte-${var.environment}-dns-googleapis"
  dns_name    = "googleapis.com."
  description = "googleapis.com hacia restricted.googleapis.com."
  visibility  = "private"
  labels      = local.common_labels

  private_visibility_config {
    networks {
      network_url = var.hub_network_id
    }
  }
}

resource "google_dns_record_set" "restricted_a" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.googleapis.name
  name         = "restricted.googleapis.com."
  type         = "A"
  ttl          = 300
  rrdatas      = var.restricted_googleapis_ips
}

resource "google_dns_record_set" "googleapis_wildcard" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.googleapis.name
  name         = "*.googleapis.com."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["restricted.googleapis.com."]
}

# gcr.io y pkg.dev hacia restricted.googleapis.com (199.36.153.4/30), como googleapis.com:
# el dominio y sus subdominios (us-docker.pkg.dev, gke.gcr.io, ...) resuelven a las mismas IPs.
resource "google_dns_managed_zone" "registries" {
  for_each = local.registry_domains

  project     = var.project_id
  name        = "banorte-${var.environment}-dns-${each.key}"
  dns_name    = each.value
  description = "${each.value} hacia restricted.googleapis.com."
  visibility  = "private"
  labels      = local.common_labels

  private_visibility_config {
    networks {
      network_url = var.hub_network_id
    }
  }
}

resource "google_dns_record_set" "registries_a" {
  for_each = local.registry_domains

  project      = var.project_id
  managed_zone = google_dns_managed_zone.registries[each.key].name
  name         = each.value
  type         = "A"
  ttl          = 300
  rrdatas      = var.restricted_googleapis_ips
}

resource "google_dns_record_set" "registries_wildcard" {
  for_each = local.registry_domains

  project      = var.project_id
  managed_zone = google_dns_managed_zone.registries[each.key].name
  name         = "*.${each.value}"
  type         = "CNAME"
  ttl          = 300
  rrdatas      = [each.value]
}

# Cada entorno consulta al hub los dominios que el hub resuelve.
resource "google_dns_managed_zone" "peering" {
  for_each = local.peering_zones

  project     = var.project_id
  name        = "banorte-${each.value.env}-dns-peer-${each.value.slug}"
  dns_name    = each.value.dns_name
  description = "Peering de ${each.value.dns_name} del entorno ${each.value.env} hacia el hub."
  visibility  = "private"
  labels      = merge(local.common_labels, { env = each.value.env })

  private_visibility_config {
    networks {
      network_url = var.env_network_ids[each.value.env]
    }
  }

  peering_config {
    target_network {
      network_url = var.hub_network_id
    }
  }
}

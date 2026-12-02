# Cloud DNS privado de corp.local, el "DNS on-premises" del demo.
resource "google_dns_managed_zone" "corp" {
  project     = local.project_id
  name        = "banorte-onprem-dns-corp-local"
  dns_name    = "corp.local."
  description = "corp.local del datacenter simulado."
  visibility  = "private"
  labels      = local.labels

  private_visibility_config {
    networks {
      network_url = google_compute_network.onprem.id
    }
  }
}

resource "google_dns_record_set" "vm" {
  project      = local.project_id
  managed_zone = google_dns_managed_zone.corp.name
  name         = "vm.corp.local."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_instance.ping.network_interface[0].network_ip]
}

# Reenvío entrante: da a la VPC una IP a la que el hub puede reenviar corp.local
# por la VPN. Es la IP que va en onprem_dns_ip del módulo dns.
#
# Cloud DNS asigna esa IP a las subredes que ya existen cuando se crea la política.
# Si la política nace antes que la subred (Terraform las creaba en paralelo) la
# política queda con enable_inbound_forwarding = true pero sin ninguna dirección
# DNS_RESOLVER, y el hub no tiene a dónde reenviar corp.local.
resource "google_dns_policy" "inbound" {
  project                   = local.project_id
  name                      = "banorte-onprem-dns-inbound"
  description               = "Reenvío entrante para las consultas de corp.local desde el hub."
  enable_inbound_forwarding = true
  enable_logging            = true

  networks {
    network_url = google_compute_network.onprem.id
  }

  depends_on = [google_compute_subnetwork.onprem]
}

# IP del reenvío entrante: Cloud DNS la toma de la subred y no la expone en la
# política, pero aparece como dirección con purpose = DNS_RESOLVER. Se lee después
# de crear la política y se queda con la que cae en la subred de esta VPC.
data "google_compute_addresses" "dns_forwarder" {
  project = local.project_id
  region  = local.region
  filter  = "purpose = \"DNS_RESOLVER\""

  depends_on = [google_dns_policy.inbound]
}

locals {
  dns_forwarder_ips = [
    for a in data.google_compute_addresses.dns_forwarder.addresses : a.address
    if cidrhost("${a.address}/${split("/", var.subnet_cidr)[1]}", 0) == cidrhost(var.subnet_cidr, 0)
  ]
}

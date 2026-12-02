variable "project_id" {
  type        = string
  description = "ID del proyecto donde vive la VPC hub."
}

variable "environment" {
  type        = string
  description = "Nombre del entorno que forma los nombres de los recursos (siempre 'hub')."
  default     = "hub"
}

variable "network" {
  type        = string
  description = "ID o self-link de la VPC donde se crea el gateway HA VPN (salida network_id de network-hub)."
}

variable "router_id" {
  type        = string
  description = "ID del Cloud Router que ya existe (projects/<p>/regions/<r>/routers/<n>), por ejemplo router_ids[\"primary\"] de network-hub. De él salen la región y el nombre."
  validation {
    condition     = can(regex("^projects/[^/]+/regions/(us-central1|us-east4)/routers/[^/]+$", var.router_id))
    error_message = "router_id debe ser projects/<proyecto>/regions/<us-central1|us-east4>/routers/<nombre>."
  }
}

variable "gcp_ranges" {
  type        = list(string)
  description = "Rangos de GCP (hub y spokes) que el Cloud Router anuncia al datacenter. Se suman 35.199.192.0/19 (DNS) y 199.36.153.4/30 (restricted.googleapis.com)."
  validation {
    condition     = length(var.gcp_ranges) > 0 && alltrue([for r in var.gcp_ranges : can(cidrnetmask(r))])
    error_message = "gcp_ranges debe tener al menos un CIDR IPv4 válido."
  }
}

variable "peer_asn" {
  type        = number
  description = "ASN BGP del datacenter."
  validation {
    condition = (
      (var.peer_asn >= 64512 && var.peer_asn <= 65534) ||
      (var.peer_asn >= 4200000000 && var.peer_asn <= 4294967294)
    )
    error_message = "peer_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
}

variable "bgp_link_cidrs" {
  type        = list(string)
  description = "Dos /30 link-local (169.254.0.0/16), uno por túnel. Cloud Router toma la primera IP y el datacenter la segunda."
  default     = ["169.254.0.0/30", "169.254.1.0/30"]
  validation {
    condition = (
      length(var.bgp_link_cidrs) == 2 &&
      alltrue([for c in var.bgp_link_cidrs : can(regex("^169\\.254\\.[0-9]{1,3}\\.[0-9]{1,3}/30$", c)) && can(cidrnetmask(c))])
    )
    error_message = "bgp_link_cidrs debe tener dos CIDR /30 dentro de 169.254.0.0/16."
  }
}

variable "peer_gcp_gateway" {
  type        = string
  description = "Self-link del gateway HA VPN del otro lado, cuando es de GCP (por ejemplo el on-premises simulado). Excluyente con peer_external_ips."
  default     = null
}

variable "peer_external_ips" {
  type        = list(string)
  description = "IPs públicas del gateway del datacenter: una (SINGLE_IP_INTERNALLY_REDUNDANT) o dos (TWO_IPS_REDUNDANCY). Excluyente con peer_gcp_gateway."
  default     = []
  validation {
    condition     = length(var.peer_external_ips) <= 2 && alltrue([for ip in var.peer_external_ips : can(cidrhost("${ip}/32", 0))])
    error_message = "peer_external_ips admite como máximo dos IPv4 válidas."
  }
  validation {
    condition     = (var.peer_gcp_gateway != null) != (length(var.peer_external_ips) > 0)
    error_message = "Indica exactamente un peer: peer_gcp_gateway o peer_external_ips."
  }
}

variable "ike_version" {
  type        = number
  description = "Versión de IKE de los túneles."
  default     = 2
  validation {
    condition     = contains([1, 2], var.ike_version)
    error_message = "ike_version debe ser 1 o 2."
  }
}

variable "shared_secret_id" {
  type        = string
  description = "ID del secreto de Secret Manager con la llave precompartida (projects/<p>/secrets/<n>), por ejemplo secret_ids[\"vpn-shared-secret\"] de 2-security. El secreto debe tener al menos una versión."
  validation {
    condition     = can(regex("^projects/[^/]+/secrets/[^/]+$", var.shared_secret_id))
    error_message = "shared_secret_id debe ser projects/<proyecto>/secrets/<nombre>."
  }
}

variable "shared_secret_version" {
  type        = number
  description = "Versión de la llave para los túneles. Súbela para rotar el secreto: el atributo es de solo escritura y Terraform no detecta el cambio de valor por sí mismo."
  default     = 1
  validation {
    condition     = var.shared_secret_version >= 1 && floor(var.shared_secret_version) == var.shared_secret_version
    error_message = "shared_secret_version debe ser un entero mayor o igual a 1."
  }
}

variable "connectivity_mode" {
  type        = string
  description = "Modo de conectividad entre hub y spokes: 'ncc' o 'peering'. Con 'ncc' los túneles se registran como radio híbrido."
  default     = "ncc"
  validation {
    condition     = contains(["ncc", "peering"], var.connectivity_mode)
    error_message = "connectivity_mode debe ser 'ncc' o 'peering'."
  }
}

variable "ncc_hub_id" {
  type        = string
  description = "ID del hub NCC (salida ncc_hub_id de network-hub). Obligatorio con connectivity_mode = 'ncc'."
  default     = ""
  validation {
    condition     = var.connectivity_mode != "ncc" || can(regex("^projects/[^/]+/locations/global/hubs/[^/]+$", var.ncc_hub_id))
    error_message = "Con connectivity_mode = 'ncc', ncc_hub_id debe ser projects/<proyecto>/locations/global/hubs/<nombre>."
  }
}

variable "ncc_site_to_site_data_transfer" {
  type        = bool
  description = "Permite que NCC transite tráfico entre sitios on-premises a través del radio híbrido. No se necesita para llegar a los radios VPC."
  default     = false
}

variable "labels" {
  type        = map(string)
  description = "Etiquetas adicionales a aplicar a todos los recursos."
  default     = {}
}

variable "state_bucket" {
  type        = string
  description = "Bucket de estado del proyecto semilla, donde están los estados de 1-org y 2-security."
}

variable "primary_region" {
  type        = string
  description = "Región de la VPC y del gateway VPN (us-central1)."
  default     = "us-central1"
  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "onprem_cidrs" {
  type        = list(string)
  description = "Rangos del datacenter simulado, que el Cloud Router anuncia al hub."
  default     = ["192.168.0.0/16"]
  validation {
    condition     = length(var.onprem_cidrs) > 0 && alltrue([for c in var.onprem_cidrs : can(cidrnetmask(c))])
    error_message = "onprem_cidrs debe tener al menos un CIDR IPv4 válido."
  }
}

variable "subnet_cidr" {
  type        = string
  description = "Subred de la VM, dentro de onprem_cidrs."
  default     = "192.168.0.0/24"
  validation {
    condition     = can(cidrnetmask(var.subnet_cidr))
    error_message = "subnet_cidr debe ser un CIDR IPv4 válido."
  }
}

variable "gcp_cidrs" {
  type        = list(string)
  description = "Rangos de GCP desde los que la VM acepta ping (hub y spokes)."
  default     = ["10.0.0.0/8"]
  validation {
    condition     = length(var.gcp_cidrs) > 0 && alltrue([for c in var.gcp_cidrs : can(cidrnetmask(c))])
    error_message = "gcp_cidrs debe tener al menos un CIDR IPv4 válido."
  }
}

variable "onprem_asn" {
  type        = number
  description = "ASN BGP del datacenter simulado. Debe coincidir con peer_asn de hybrid-connectivity en el hub."
  default     = 64513
  validation {
    condition     = var.onprem_asn >= 64512 && var.onprem_asn <= 65534
    error_message = "onprem_asn debe ser un ASN privado de 16 bits (64512-65534)."
  }
}

variable "hub_asn" {
  type        = number
  description = "ASN del Cloud Router del hub; el bgp_asn de network-hub (por defecto 64514). Debe ser distinto de onprem_asn."
  default     = 64514
  validation {
    condition = (
      (var.hub_asn >= 64512 && var.hub_asn <= 65534) ||
      (var.hub_asn >= 4200000000 && var.hub_asn <= 4294967294)
    )
    error_message = "hub_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
  validation {
    condition     = var.hub_asn != var.onprem_asn
    error_message = "hub_asn y onprem_asn deben ser distintos: son dos sistemas autónomos (eBGP)."
  }
}

variable "bgp_link_cidrs" {
  type        = list(string)
  description = "Dos /30 link-local, uno por túnel; los mismos que hybrid-connectivity en el hub. El hub toma la primera IP y este lado la segunda."
  default     = ["169.254.0.0/30", "169.254.1.0/30"]
  validation {
    condition = (
      length(var.bgp_link_cidrs) == 2 &&
      alltrue([for c in var.bgp_link_cidrs : can(regex("^169\\.254\\.[0-9]{1,3}\\.[0-9]{1,3}/30$", c)) && can(cidrnetmask(c))])
    )
    error_message = "bgp_link_cidrs debe tener dos CIDR /30 dentro de 169.254.0.0/16."
  }
}

variable "create_tunnels" {
  type        = bool
  description = "Crea los túneles y las sesiones BGP hacia el hub. Déjala en false hasta que el hub tenga su gateway (ver README: el hub y este lado se necesitan mutuamente)."
  default     = false
}

variable "shared_secret_version" {
  type        = number
  description = "Versión de la llave de los túneles; la misma que shared_secret_version del hub."
  default     = 1
  validation {
    condition     = var.shared_secret_version >= 1 && floor(var.shared_secret_version) == var.shared_secret_version
    error_message = "shared_secret_version debe ser un entero mayor o igual a 1."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env se fija a common y managed_by a terraform."
  type        = map(string)
  default = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
  nullable = false

  validation {
    condition     = alltrue([for k in ["app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir app, owner y cost_center."
  }
}

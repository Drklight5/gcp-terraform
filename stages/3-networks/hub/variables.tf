variable "org_id" {
  type        = string
  description = "ID numérico de la organización; es el padre de la política de firewall jerárquica."
  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id debe ser numérico."
  }
}

variable "seed_project_id" {
  type        = string
  description = "Proyecto semilla: proyecto de cuota y de facturación de las APIs (user_project_override)."
}

variable "state_bucket" {
  type        = string
  description = "Bucket de estado del proyecto semilla, donde están los estados de 1-org, 2-security y onprem-sim."
}

variable "primary_region" {
  type        = string
  description = "Región primaria (us-central1). Aloja el gateway HA VPN."
  default     = "us-central1"
  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "dr_region" {
  type        = string
  description = "Región de DR (us-east4)."
  default     = "us-east4"
  validation {
    condition     = contains(["us-central1", "us-east4"], var.dr_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "subnet_cidrs" {
  type = object({
    primary = string
    dr      = string
  })
  description = "Subredes del hub: primary en la región primaria y dr en la de DR. Dentro de hub_cidr."
  default = {
    primary = "10.0.0.0/24"
    dr      = "10.0.1.0/24"
  }
  validation {
    condition     = alltrue([for c in values(var.subnet_cidrs) : can(cidrnetmask(c))])
    error_message = "subnet_cidrs debe tener CIDR IPv4 válidos."
  }
}

variable "hub_cidr" {
  type        = string
  description = "Rango completo del hub; se anuncia al datacenter junto con spoke_cidrs."
  default     = "10.0.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.hub_cidr))
    error_message = "hub_cidr debe ser un CIDR IPv4 válido."
  }
}

variable "spoke_cidrs" {
  type        = map(string)
  description = "Rango de cada entorno (dev, qa, prod); se anuncia al datacenter. Debe coincidir con el plan IP de envs/<entorno>."
  default = {
    dev  = "10.10.0.0/16"
    qa   = "10.20.0.0/16"
    prod = "10.30.0.0/16"
  }
  validation {
    condition     = alltrue([for e, c in var.spoke_cidrs : contains(["dev", "qa", "prod"], e) && can(cidrnetmask(c))])
    error_message = "spoke_cidrs solo admite las claves dev, qa y prod con CIDR IPv4 válidos."
  }
}

variable "onprem_cidrs" {
  type        = list(string)
  description = "Rangos del datacenter; la política jerárquica les permite llegar a las etiquetas permitidas."
  default     = ["192.168.0.0/16"]
  validation {
    condition     = length(var.onprem_cidrs) > 0 && alltrue([for c in var.onprem_cidrs : can(cidrnetmask(c))])
    error_message = "onprem_cidrs debe tener al menos un CIDR IPv4 válido."
  }
}

variable "connectivity_mode" {
  type        = string
  description = "Modo de conectividad entre hub y spokes: 'ncc' o 'peering'. Las raíces de los entornos deben usar el mismo."
  default     = "ncc"
  validation {
    condition     = contains(["ncc", "peering"], var.connectivity_mode)
    error_message = "connectivity_mode debe ser 'ncc' o 'peering'."
  }
}

variable "bgp_asn" {
  type        = number
  description = "ASN BGP de los Cloud Routers del hub. Distinto de onprem_asn."
  default     = 64514
  validation {
    condition = (
      (var.bgp_asn >= 64512 && var.bgp_asn <= 65534) ||
      (var.bgp_asn >= 4200000000 && var.bgp_asn <= 4294967294)
    )
    error_message = "bgp_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
}

variable "onprem_asn" {
  type        = number
  description = "ASN BGP del datacenter (peer_asn). Debe coincidir con onprem_asn de onprem-sim."
  default     = 64513
  validation {
    condition = (
      (var.onprem_asn >= 64512 && var.onprem_asn <= 65534) ||
      (var.onprem_asn >= 4200000000 && var.onprem_asn <= 4294967294)
    )
    error_message = "onprem_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
  validation {
    condition     = var.onprem_asn != var.bgp_asn
    error_message = "onprem_asn y bgp_asn deben ser distintos: son dos sistemas autónomos (eBGP)."
  }
}

variable "shared_secret_version" {
  type        = number
  description = "Versión de la llave de los túneles; la misma que shared_secret_version de onprem-sim. Súbela para rotar el secreto."
  default     = 1
  validation {
    condition     = var.shared_secret_version >= 1 && floor(var.shared_secret_version) == var.shared_secret_version
    error_message = "shared_secret_version debe ser un entero mayor o igual a 1."
  }
}

variable "connect_onprem_sim" {
  type        = bool
  description = "Segunda pasada (ver README de la etapa): lee el estado de onprem-sim y crea la VPN hacia su gateway, el radio híbrido de NCC y el reenvío de corp.local. Requiere que onprem-sim ya tenga su gateway y su DNS (con false, la primera pasada)."
  default     = true
}

variable "onprem_dns_ip" {
  type        = string
  description = "IP del DNS on-premises si onprem-sim no la publica (dns_inbound_forwarder_ip es null). Solo se usa con connect_onprem_sim = true. Respaldo: si el estado de onprem-sim publica la IP, esa tiene prioridad. 192.168.0.4 es la que Cloud DNS asignó al reenvío entrante de la demo; quitarla cuando onprem-sim ya la publique en su estado."
  default     = "192.168.0.4"
  validation {
    condition     = var.onprem_dns_ip == null || can(cidrhost("${var.onprem_dns_ip}/32", 0))
    error_message = "onprem_dns_ip debe ser una IPv4 válida."
  }
}

variable "dns_envs" {
  type        = list(string)
  description = "Entornos cuya VPC ya existe y recibe zonas privadas y de peering (tercera pasada). Cada uno se lee del estado de 3-networks/<entorno>."
  default     = ["dev", "prod"]
  validation {
    condition     = alltrue([for e in var.dns_envs : contains(["dev", "qa", "prod"], e)])
    error_message = "dns_envs solo admite dev, qa y prod."
  }
  validation {
    condition     = length(var.dns_envs) == 0 || var.connect_onprem_sim
    error_message = "dns_envs necesita connect_onprem_sim = true: las zonas se crean con el módulo dns, que reenvía corp.local."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env se fija a hub y managed_by a terraform."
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

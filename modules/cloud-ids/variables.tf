variable "enable_cloud_ids" {
  description = "Crea el endpoint de Cloud IDS y el espejo de paquetes. Es costoso: por defecto false."
  type        = bool
  default     = false
  nullable    = false
}

variable "project_id" {
  description = "Proyecto donde se crean el endpoint y el espejo de paquetes."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto válido."
  }
}

variable "environment" {
  description = "Entorno: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment debe ser dev, qa o prod."
  }
}

variable "domain" {
  description = "Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>)."
  type        = string
  default     = "net"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "zone" {
  description = "Zona del endpoint (el endpoint de Cloud IDS es zonal). La región del espejo de paquetes sale de ella."
  type        = string
  default     = "us-central1-a"

  validation {
    condition     = can(regex("^(us-central1|us-east4)-[a-f]$", var.zone))
    error_message = "zone debe estar en us-central1 o us-east4 (ej. us-central1-a)."
  }
}

variable "network_id" {
  description = "VPC que inspecciona el endpoint: projects/<proyecto>/global/networks/<vpc>."
  type        = string

  validation {
    condition     = can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/global/networks/[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", var.network_id))
    error_message = "network_id debe tener el formato projects/<proyecto>/global/networks/<vpc>."
  }
}

variable "severity" {
  description = "Severidad mínima de las amenazas que se detectan."
  type        = string
  default     = "MEDIUM"

  validation {
    condition     = contains(["INFORMATIONAL", "LOW", "MEDIUM", "HIGH", "CRITICAL"], var.severity)
    error_message = "severity debe ser INFORMATIONAL, LOW, MEDIUM, HIGH o CRITICAL."
  }
}

variable "threat_exceptions" {
  description = "IDs de amenazas que el endpoint ignora."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "mirrored_subnetworks" {
  description = "Self links de las subredes cuyo tráfico se espeja."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "mirrored_instances" {
  description = "Self links de las VM cuyo tráfico se espeja."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "mirrored_tags" {
  description = "Etiquetas de red (network tags) de las VM cuyo tráfico se espeja."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = !var.enable_cloud_ids || length(var.mirrored_subnetworks) + length(var.mirrored_instances) + length(var.mirrored_tags) > 0
    error_message = "Con enable_cloud_ids = true indica qué espejar: mirrored_subnetworks, mirrored_instances o mirrored_tags."
  }
}

variable "mirror_cidr_ranges" {
  description = "Solo se espeja el tráfico de o hacia estos CIDRs. Vacío = todo el tráfico."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for c in var.mirror_cidr_ranges : can(cidrnetmask(c))])
    error_message = "Cada elemento de mirror_cidr_ranges debe ser un CIDR IPv4 válido."
  }
}

variable "mirror_direction" {
  description = "Dirección del tráfico espejado: BOTH, INGRESS o EGRESS."
  type        = string
  default     = "BOTH"

  validation {
    condition     = contains(["BOTH", "INGRESS", "EGRESS"], var.mirror_direction)
    error_message = "mirror_direction debe ser BOTH, INGRESS o EGRESS."
  }
}

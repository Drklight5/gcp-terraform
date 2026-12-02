variable "project_id" {
  description = "ID del proyecto donde se crea la instancia."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto GCP válido."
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

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "name_suffix" {
  description = "Sufijo del nombre de la instancia (banorte-<entorno>-<dominio>-<name_suffix>)."
  type        = string
  default     = "redis"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,29}[a-z0-9]$", var.name_suffix))
    error_message = "name_suffix debe tener 2-31 caracteres: minúsculas, dígitos o guiones, sin guion al inicio ni al final."
  }
}

variable "region" {
  description = "Región de la instancia: us-central1 o us-east4."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "zone" {
  description = "Zona de la instancia dentro de region. null deja que GCP la elija."
  type        = string
  default     = null

  validation {
    condition     = var.zone == null || try(startswith(var.zone, "${var.region}-"), false)
    error_message = "zone debe pertenecer a region (por ejemplo us-central1-a)."
  }
}

variable "network_id" {
  description = "ID completo de la VPC autorizada, con acceso a servicios privados (projects/<p>/global/networks/<n>)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe ser projects/<proyecto>/global/networks/<nombre>."
  }
}

variable "reserved_ip_range" {
  description = "Nombre del rango de acceso a servicios privados donde se asigna la IP. null usa cualquiera de los rangos de la conexión."
  type        = string
  default     = null

  validation {
    condition     = var.reserved_ip_range == null || can(regex("^[a-z]([-a-z0-9]*[a-z0-9])?$", var.reserved_ip_range))
    error_message = "reserved_ip_range debe ser el nombre de un rango (minúsculas, dígitos o guiones)."
  }
}

variable "tier" {
  description = "BASIC (un nodo, sin réplica) o STANDARD_HA (réplica en otra zona)."
  type        = string
  default     = "BASIC"

  validation {
    condition     = contains(["BASIC", "STANDARD_HA"], var.tier)
    error_message = "tier debe ser BASIC o STANDARD_HA."
  }
}

variable "memory_size_gb" {
  description = "Memoria en GB (1-300)."
  type        = number
  default     = 1

  validation {
    condition     = var.memory_size_gb >= 1 && var.memory_size_gb <= 300 && floor(var.memory_size_gb) == var.memory_size_gb
    error_message = "memory_size_gb debe ser un entero entre 1 y 300."
  }
}

variable "redis_version" {
  description = "Versión de Redis (REDIS_<mayor>_<menor>)."
  type        = string
  default     = "REDIS_7_2"

  validation {
    condition     = can(regex("^REDIS_[0-9]+(_[0-9]+)?$", var.redis_version))
    error_message = "redis_version debe ser REDIS_<mayor>_<menor>."
  }
}

variable "kms_key_id" {
  description = "Llave CMEK (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la misma región que la instancia."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }

  validation {
    condition     = try(split("/", var.kms_key_id)[3] == var.region, false)
    error_message = "kms_key_id debe estar en la misma región que la instancia (region)."
  }
}

variable "deletion_protection" {
  description = "Impide que Terraform borre la instancia."
  type        = bool
  default     = true
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. El módulo agrega env y managed_by = terraform."
  type        = map(string)
  nullable    = false

  validation {
    condition     = alltrue([for k in ["app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir app, owner y cost_center."
  }
}

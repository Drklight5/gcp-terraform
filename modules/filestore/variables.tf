variable "enable_filestore" {
  description = "Crea la instancia. false por defecto: Filestore cobra por la capacidad mínima del tier aunque no se use."
  type        = bool
  default     = false
}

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
  default     = "nfs"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,29}[a-z0-9]$", var.name_suffix))
    error_message = "name_suffix debe tener 2-31 caracteres: minúsculas, dígitos o guiones, sin guion al inicio ni al final."
  }
}

variable "zone" {
  description = "Zona de la instancia (los tiers BASIC y ZONAL son zonales), en us-central1 o us-east4."
  type        = string
  default     = "us-central1-a"

  validation {
    condition     = can(regex("^(us-central1|us-east4)-[a-z]$", var.zone))
    error_message = "zone debe ser una zona de us-central1 o us-east4 (por ejemplo us-central1-a)."
  }
}

variable "tier" {
  description = "Tier de servicio: BASIC_HDD (mínimo 1024 GB), BASIC_SSD (mínimo 2560 GB) o ZONAL (mínimo 1024 GB)."
  type        = string
  default     = "BASIC_HDD"

  validation {
    condition     = contains(["BASIC_HDD", "BASIC_SSD", "ZONAL"], var.tier)
    error_message = "tier debe ser BASIC_HDD, BASIC_SSD o ZONAL."
  }
}

variable "share_name" {
  description = "Nombre del recurso compartido NFS."
  type        = string
  default     = "share1"

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,15}$", var.share_name))
    error_message = "share_name debe empezar con letra y tener hasta 16 caracteres: minúsculas, dígitos o guiones bajos."
  }
}

variable "capacity_gb" {
  description = "Capacidad del recurso compartido en GB. Mínimo 1024 (2560 en BASIC_SSD)."
  type        = number
  default     = 1024

  validation {
    condition     = floor(var.capacity_gb) == var.capacity_gb && var.capacity_gb >= (var.tier == "BASIC_SSD" ? 2560 : 1024)
    error_message = "capacity_gb debe ser un entero de al menos 1024 GB (2560 en BASIC_SSD)."
  }
}

variable "network_id" {
  description = "ID completo de la VPC con acceso a servicios privados (projects/<p>/global/networks/<n>)."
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

variable "kms_key_id" {
  description = "Llave CMEK (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la región de la zona."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }

  validation {
    condition     = try(startswith(var.zone, "${split("/", var.kms_key_id)[3]}-"), false)
    error_message = "kms_key_id debe estar en la región de zone."
  }
}

variable "deletion_protection" {
  description = "Protege la instancia contra borrado en la API."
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

variable "project_id" {
  description = "ID del proyecto donde se crean las instancias (el de servicio en Shared VPC)."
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
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,10}$", var.domain))
    error_message = "domain debe tener 2-11 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "region" {
  description = "Región del grupo de instancias. Solo us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "distribution_zones" {
  description = "Zonas del grupo regional. Vacío deja que GCP elija; para una sola instancia use una zona."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for z in var.distribution_zones : can(regex("^(us-central1|us-east4)-[a-z]$", z))])
    error_message = "Cada zona debe tener el formato <región>-<letra> con región us-central1 o us-east4."
  }
}

variable "subnetwork_id" {
  description = "ID completo de la subred: projects/<proyecto>/regions/<región>/subnetworks/<subred>."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/regions/[^/]+/subnetworks/[^/]+$", var.subnetwork_id))
    error_message = "subnetwork_id debe tener el formato projects/<proyecto>/regions/<región>/subnetworks/<subred>."
  }
}

variable "subnetwork_project" {
  description = "Proyecto dueño de la subred (host de Shared VPC). null lo deduce de subnetwork_id."
  type        = string
  default     = null

  validation {
    condition     = var.subnetwork_project == null || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", coalesce(var.subnetwork_project, "x")))
    error_message = "subnetwork_project debe ser un ID de proyecto GCP válido."
  }
}

variable "service_account_email" {
  description = "Correo de la cuenta de servicio de las instancias (no se usa la de Compute por defecto)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+@[a-z0-9-]+\\.iam\\.gserviceaccount\\.com$", var.service_account_email))
    error_message = "service_account_email debe ser el correo de una cuenta de servicio."
  }
}

variable "disk_kms_key_id" {
  description = "ID de la llave KMS (CMEK) que cifra el disco de las instancias."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.disk_kms_key_id))
    error_message = "disk_kms_key_id debe ser el ID de una llave: projects/<p>/locations/<l>/keyRings/<k>/cryptoKeys/<c>."
  }
}

variable "machine_type" {
  description = "Tipo de máquina."
  type        = string
  default     = "e2-small"

  validation {
    condition     = contains(["e2-small", "e2-medium", "e2-standard-2", "e2-standard-4"], var.machine_type)
    error_message = "machine_type debe ser e2-small, e2-medium, e2-standard-2 o e2-standard-4."
  }
}

variable "source_image" {
  description = "Imagen del disco de arranque (debe soportar Shielded VM)."
  type        = string
  default     = "projects/debian-cloud/global/images/family/debian-12"
}

variable "disk_size_gb" {
  description = "Tamaño del disco de arranque, en GB."
  type        = number
  default     = 20

  validation {
    condition     = var.disk_size_gb >= 10 && var.disk_size_gb <= 500 && floor(var.disk_size_gb) == var.disk_size_gb
    error_message = "disk_size_gb debe ser un entero entre 10 y 500."
  }
}

variable "network_tags" {
  description = "Etiquetas de red de las instancias, para dirigir reglas de firewall (incluido el health check)."
  type        = list(string)
  default     = []
}

variable "startup_script" {
  description = "Script de arranque opcional."
  type        = string
  default     = null
}

variable "named_ports" {
  description = "Puertos con nombre del grupo, para el balanceador (nombre => puerto)."
  type        = map(number)
  default     = { http = 80 }

  validation {
    condition     = alltrue([for p in values(var.named_ports) : p >= 1 && p <= 65535])
    error_message = "Cada puerto debe estar entre 1 y 65535."
  }
}

variable "health_check" {
  description = "Health check HTTP del autohealing."
  type = object({
    port               = optional(number, 80)
    request_path       = optional(string, "/")
    check_interval_sec = optional(number, 10)
    timeout_sec        = optional(number, 5)
  })
  default = {}

  validation {
    condition     = var.health_check.port >= 1 && var.health_check.port <= 65535 && startswith(var.health_check.request_path, "/")
    error_message = "health_check.port debe estar entre 1 y 65535 y request_path debe empezar con /."
  }

  validation {
    condition     = var.health_check.timeout_sec <= var.health_check.check_interval_sec
    error_message = "health_check.timeout_sec no puede exceder check_interval_sec."
  }
}

variable "auto_healing_initial_delay_sec" {
  description = "Segundos que se espera tras crear una instancia antes de evaluar su salud."
  type        = number
  default     = 120

  validation {
    condition     = var.auto_healing_initial_delay_sec >= 0 && var.auto_healing_initial_delay_sec <= 3600
    error_message = "auto_healing_initial_delay_sec debe estar entre 0 y 3600."
  }
}

variable "min_replicas" {
  description = "Mínimo de instancias del autoescalador."
  type        = number
  default     = 1

  validation {
    condition     = var.min_replicas >= 1 && floor(var.min_replicas) == var.min_replicas
    error_message = "min_replicas debe ser un entero mayor o igual que 1."
  }
}

variable "max_replicas" {
  description = "Máximo de instancias del autoescalador."
  type        = number
  default     = 1

  validation {
    condition     = var.max_replicas >= var.min_replicas && floor(var.max_replicas) == var.max_replicas
    error_message = "max_replicas debe ser un entero mayor o igual que min_replicas."
  }
}

variable "cpu_target" {
  description = "Utilización de CPU objetivo del autoescalador (0-1)."
  type        = number
  default     = 0.6

  validation {
    condition     = var.cpu_target > 0 && var.cpu_target <= 1
    error_message = "cpu_target debe estar en (0, 1]."
  }
}

variable "cooldown_period_sec" {
  description = "Segundos de espera del autoescalador tras iniciar una instancia."
  type        = number
  default     = 60

  validation {
    condition     = var.cooldown_period_sec >= 0
    error_message = "cooldown_period_sec no puede ser negativo."
  }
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

variable "project_id" {
  description = "ID del proyecto donde se crea la política."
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
  description = "Dominio funcional usado en el nombre (banorte-<entorno>-<dominio>-armor)."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "owasp_sensitivity" {
  description = "Sensibilidad de las reglas OWASP (1 = pocos falsos positivos, 4 = la más estricta)."
  type        = number
  default     = 1

  validation {
    condition     = contains([0, 1, 2, 3, 4], var.owasp_sensitivity)
    error_message = "owasp_sensitivity debe ser un entero entre 0 y 4."
  }
}

variable "preview" {
  description = "Modo vista previa: las reglas solo registran lo que bloquearían. Útil para afinar antes de aplicar."
  type        = bool
  default     = false
  nullable    = false
}

variable "rate_limit" {
  description = "Límite de peticiones por IP: más de count en interval_sec cuenta como exceso; si hay ban_threshold_count excesos en ban_threshold_interval_sec, la IP se bloquea ban_duration_sec."
  type = object({
    count                      = optional(number, 100)
    interval_sec               = optional(number, 60)
    ban_threshold_count        = optional(number, 300)
    ban_threshold_interval_sec = optional(number, 60)
    ban_duration_sec           = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.rate_limit.count >= 1 && contains([10, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700, 3600], var.rate_limit.interval_sec)
    error_message = "rate_limit.count debe ser >= 1 e interval_sec uno de los intervalos que admite Cloud Armor (10, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700 o 3600)."
  }

  validation {
    condition     = var.rate_limit.ban_threshold_count >= 1 && contains([10, 30, 60, 120, 180, 240, 300, 600, 900, 1200, 1800, 2700, 3600], var.rate_limit.ban_threshold_interval_sec)
    error_message = "rate_limit.ban_threshold_count debe ser >= 1 y ban_threshold_interval_sec uno de los intervalos que admite Cloud Armor."
  }

  validation {
    condition     = var.rate_limit.ban_duration_sec >= 60 && var.rate_limit.ban_duration_sec <= 86400
    error_message = "rate_limit.ban_duration_sec debe estar entre 60 y 86400 segundos."
  }
}

variable "enable_adaptive_protection" {
  description = "Activa Adaptive Protection (defensa DDoS de capa 7). Con Cloud Armor Enterprise tiene costo."
  type        = bool
  default     = true
  nullable    = false
}

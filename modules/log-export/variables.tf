variable "org_id" {
  description = "ID numérico de la organización de la que se exportan los logs."
  type        = string

  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id debe contener solo dígitos, sin el prefijo organizations/."
  }
}

variable "logging_project_id" {
  description = "ID del proyecto de logging donde se crea el bucket de logs."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.logging_project_id))
    error_message = "logging_project_id debe ser un ID de proyecto GCP válido."
  }
}

variable "environment" {
  description = "Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0)."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod", "common", "bootstrap"], var.environment)
    error_message = "environment debe ser dev, qa, prod, common o bootstrap."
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

variable "location" {
  description = "Región del bucket de logs: us-central1 (primaria) o us-east4 (DR). No se puede cambiar después de crearlo."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.location)
    error_message = "location debe ser us-central1 o us-east4."
  }
}

variable "retention_days" {
  description = "Días de retención de los logs en el bucket (1 a 3650)."
  type        = number
  default     = 365

  validation {
    condition     = try(var.retention_days >= 1 && var.retention_days <= 3650 && floor(var.retention_days) == var.retention_days, false)
    error_message = "retention_days debe ser un entero entre 1 y 3650."
  }
}

variable "locked" {
  description = "Bloquea el bucket de logs. IRREVERSIBLE: impide cambiar la retención y borrar el bucket mientras tenga logs."
  type        = bool
  default     = false
  nullable    = false
}

variable "filter" {
  description = "Filtro del sink. Por defecto exporta todos los logs de auditoría (Cloud Audit Logs)."
  type        = string
  default     = "logName:\"cloudaudit.googleapis.com\""

  validation {
    condition     = try(length(trimspace(var.filter)) > 0, false)
    error_message = "filter no puede estar vacío: un sink sin filtro exporta todos los logs."
  }
}

variable "kms_key_id" {
  description = "Llave CMEK del bucket de logs (projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>), en la misma región. null usa el cifrado de Google."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_id == null || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }
}

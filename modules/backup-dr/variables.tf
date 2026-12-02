variable "project_id" {
  description = "ID del proyecto donde se crea la bóveda de respaldos."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto GCP válido."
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
  description = "Región de la bóveda: us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.location)
    error_message = "location debe ser us-central1 o us-east4."
  }
}

variable "minimum_retention_days" {
  description = "Retención mínima obligatoria de cada respaldo, en días (entero, al menos 1). Se puede ampliar después, no reducir; el servicio puede imponer sus propios límites."
  type        = number
  default     = 7

  validation {
    condition     = try(var.minimum_retention_days >= 1 && floor(var.minimum_retention_days) == var.minimum_retention_days, false)
    error_message = "minimum_retention_days debe ser un entero de al menos 1."
  }
}

variable "force_update" {
  description = "Permite ampliar la retención mínima aunque el plan de respaldo expire antes (el servicio lo rechaza sin esta opción)."
  type        = bool
  default     = false
  nullable    = false
}

variable "access_restriction" {
  description = "Quién puede usar la bóveda: WITHIN_PROJECT, WITHIN_ORGANIZATION, UNRESTRICTED o WITHIN_ORG_BUT_UNRESTRICTED_FOR_BA."
  type        = string
  default     = "WITHIN_ORGANIZATION"

  validation {
    condition     = contains(["WITHIN_PROJECT", "WITHIN_ORGANIZATION", "UNRESTRICTED", "WITHIN_ORG_BUT_UNRESTRICTED_FOR_BA"], var.access_restriction)
    error_message = "access_restriction debe ser WITHIN_PROJECT, WITHIN_ORGANIZATION, UNRESTRICTED o WITHIN_ORG_BUT_UNRESTRICTED_FOR_BA."
  }
}

variable "kms_key_id" {
  description = "Llave CMEK de la bóveda (projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>), en la misma región. null usa el cifrado de Google."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_id == null || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }
}

variable "deletion_policy" {
  description = "Qué hace Terraform al destruir: PREVENT (falla), DELETE o ABANDON (la quita del estado sin borrarla). DELETE solo en pruebas."
  type        = string
  default     = "PREVENT"

  validation {
    condition     = contains(["PREVENT", "DELETE", "ABANDON"], var.deletion_policy)
    error_message = "deletion_policy debe ser PREVENT, DELETE o ABANDON."
  }
}

variable "description" {
  description = "Descripción de la bóveda."
  type        = string
  default     = "Bóveda de respaldos de la landing zone."
}

variable "labels" {
  description = "Etiquetas obligatorias: env, app, owner, cost_center. managed_by se fuerza a terraform."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner y cost_center."
  }
}

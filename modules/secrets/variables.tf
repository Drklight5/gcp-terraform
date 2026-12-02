variable "project_id" {
  description = "ID del proyecto donde se crean los secretos."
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

variable "kms_key_ids" {
  description = "Llave CMEK de cada réplica: { \"us-central1\" = <llave>, \"us-east4\" = <llave> }. Cada llave (projects/<p>/locations/<región>/keyRings/<kr>/cryptoKeys/<k>) debe estar en la región de su réplica."
  type        = map(string)

  validation {
    condition     = toset(keys(var.kms_key_ids)) == toset(["us-central1", "us-east4"])
    error_message = "kms_key_ids debe tener exactamente las claves us-central1 y us-east4."
  }

  validation {
    condition = alltrue([
      for region, key in var.kms_key_ids :
      can(regex("^projects/[^/]+/locations/${region}/keyRings/[^/]+/cryptoKeys/[^/]+$", key))
    ])
    error_message = "Cada llave debe tener el formato projects/<p>/locations/<región>/keyRings/<kr>/cryptoKeys/<k> y estar en la región de su clave."
  }
}

variable "secrets" {
  description = "Secretos por crear (nombre corto => configuración). El ID queda banorte-<entorno>-<dominio>-<nombre>. iam_members: permisos sobre ese secreto (role y member). No lleva valores."
  type = map(object({
    iam_members = optional(list(object({
      role   = string
      member = string
    })), [])
  }))

  validation {
    condition     = length(var.secrets) > 0
    error_message = "Se requiere al menos un secreto."
  }

  validation {
    condition     = alltrue([for name in keys(var.secrets) : can(regex("^[a-z][a-z0-9-]{1,40}$", name))])
    error_message = "Cada nombre debe tener 2-41 caracteres: minúsculas, dígitos o guiones, empezando con letra."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.secrets) : [
        for b in s.iam_members : contains([
          "roles/secretmanager.secretAccessor",
          "roles/secretmanager.secretVersionAdder",
          "roles/secretmanager.viewer",
        ], b.role)
      ]
    ]))
    error_message = "role debe ser roles/secretmanager.secretAccessor, roles/secretmanager.secretVersionAdder o roles/secretmanager.viewer."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.secrets) : [
        for b in s.iam_members : can(regex("^(serviceAccount|group|user):[^@ ]+@[^@ ]+$", b.member))
      ]
    ]))
    error_message = "member debe tener el formato serviceAccount:<correo>, group:<correo> o user:<correo>."
  }
}

variable "deletion_protection" {
  description = "Impide borrar los secretos con Terraform. false solo en pruebas."
  type        = bool
  default     = true
  nullable    = false
}

variable "labels" {
  description = "Etiquetas obligatorias: env, app, owner, cost_center. managed_by se fuerza a terraform."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner y cost_center."
  }
}

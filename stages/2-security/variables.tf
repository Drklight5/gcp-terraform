variable "org_id" {
  description = "ID numérico de la organización."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{6,20}$", var.org_id))
    error_message = "org_id debe ser numérico."
  }
}

variable "state_bucket" {
  description = "Bucket de estado de Terraform (salida tfstate_bucket de 0-bootstrap)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._-]{1,220}$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

variable "primary_region" {
  description = "Región primaria: us-central1 o us-east4 (DR). Región de la bóveda de respaldos; los key rings se crean en las dos."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "primary_region debe ser us-central1 o us-east4."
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

variable "rotation_period" {
  description = "Rotación de las llaves, en segundos con sufijo 's'. Máximo 90 días (7776000s)."
  type        = string
  default     = "7776000s"

  validation {
    condition = (
      can(regex("^[0-9]+s$", var.rotation_period)) &&
      try(tonumber(trimsuffix(var.rotation_period, "s")) >= 86400 && tonumber(trimsuffix(var.rotation_period, "s")) <= 7776000, false)
    )
    error_message = "rotation_period debe estar entre 86400s (1 día) y 7776000s (90 días)."
  }
}

variable "protection_level" {
  description = "Nivel de protección de las llaves: SOFTWARE o HSM."
  type        = string
  default     = "SOFTWARE"

  validation {
    condition     = contains(["SOFTWARE", "HSM"], var.protection_level)
    error_message = "protection_level debe ser SOFTWARE o HSM."
  }
}

variable "key_members" {
  description = "Cuentas que pueden cifrar y descifrar con una llave (en las dos regiones), por servicio: sql, storage, filestore, pd, gke o secrets. Agentes de servicio como serviceAccount:service-<número>@gcp-sa-cloud-sql.iam.gserviceaccount.com; se agregan cuando existen los proyectos que los usan."
  type        = map(list(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for k in keys(var.key_members) : contains(["sql", "storage", "filestore", "pd", "gke", "secrets"], k)])
    error_message = "Las claves de key_members deben ser sql, storage, filestore, pd, gke o secrets."
  }

  validation {
    condition     = alltrue(flatten([for members in values(var.key_members) : [for m in members : can(regex("^serviceAccount:[^@ ]+@[^@ ]+$", m))]]))
    error_message = "Cada miembro debe tener el formato serviceAccount:<correo>."
  }
}

variable "secrets" {
  description = "Secretos base de las aplicaciones (sin valores): nombre corto => iam_members (role y member). El ID queda banorte-common-sec-<nombre>."
  type = map(object({
    iam_members = optional(list(object({
      role   = string
      member = string
    })), [])
  }))
  default = {
    "db-password"     = {}
    "api-key"         = {}
    "jwt-signing-key" = {}
    "tls-private-key" = {}
  }
  nullable = false
}

variable "create_vpn_secret" {
  description = "Crea el secreto vpn-shared-secret (clave compartida de la VPN hacia el datacenter) y da acceso de lectura a sa-tf-networks. Solo el contenedor: el valor se carga fuera de Terraform."
  type        = bool
  default     = true
  nullable    = false
}

variable "secrets_deletion_protection" {
  description = "Impide borrar los secretos con Terraform."
  type        = bool
  default     = true
  nullable    = false
}

variable "prod_project_numbers" {
  description = "Números de los proyectos de prod que entran al perímetro (solo dígitos). Se agregan en la fase 5; mientras tanto el perímetro solo protege el proyecto de seguridad."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for n in var.prod_project_numbers : can(regex("^[0-9]+$", n))])
    error_message = "Cada proyecto debe ser un número, sin el prefijo projects/."
  }
}

variable "extra_ingress_policies" {
  description = "Reglas de entrada adicionales del perímetro de prod (mismo formato que ingress_policies del módulo vpc-sc). Las de las cuentas de Terraform ya se incluyen."
  type = list(object({
    title = optional(string)
    from = object({
      identity_type = optional(string)
      identities    = optional(list(string), [])
      sources = optional(list(object({
        access_level = optional(string)
        resource     = optional(string)
      })), [])
    })
    to = object({
      resources = optional(list(string), [])
      operations = optional(list(object({
        service_name = string
        method_selectors = optional(list(object({
          method     = optional(string)
          permission = optional(string)
        })), [])
      })), [])
    })
  }))
  default  = []
  nullable = false
}

variable "enforce_perimeter" {
  description = "false: el perímetro queda en dry run y solo registra violaciones. true: lo aplica. Revisa antes los logs del dry run."
  type        = bool
  default     = false
  nullable    = false
}

variable "backup_retention_days" {
  description = "Retención mínima de cada respaldo de la bóveda, en días."
  type        = number
  default     = 7

  validation {
    condition     = try(var.backup_retention_days >= 1 && floor(var.backup_retention_days) == var.backup_retention_days, false)
    error_message = "backup_retention_days debe ser un entero de al menos 1."
  }
}

variable "backup_deletion_policy" {
  description = "Qué hace Terraform al destruir la bóveda: PREVENT, DELETE o ABANDON."
  type        = string
  default     = "PREVENT"

  validation {
    condition     = contains(["PREVENT", "DELETE", "ABANDON"], var.backup_deletion_policy)
    error_message = "backup_deletion_policy debe ser PREVENT, DELETE o ABANDON."
  }
}

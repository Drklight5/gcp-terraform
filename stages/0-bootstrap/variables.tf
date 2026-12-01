variable "org_id" {
  description = "ID numérico de la organización."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{6,20}$", var.org_id))
    error_message = "org_id debe ser numérico."
  }
}

variable "bootstrap_folder_id" {
  description = "ID numérico de la carpeta bootstrap existente, sin el prefijo folders/."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{6,20}$", var.bootstrap_folder_id))
    error_message = "bootstrap_folder_id debe ser numérico, sin el prefijo folders/."
  }
}

variable "seed_project_id" {
  description = "ID del proyecto semilla existente."
  type        = string
  default     = "terraform-bnt"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.seed_project_id))
    error_message = "seed_project_id debe tener 6-30 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "seed_project_name" {
  description = "Nombre visible del proyecto semilla."
  type        = string
  default     = "banorte-bootstrap-seed"

  validation {
    condition     = can(regex("^banorte-[a-z0-9-]{1,22}$", var.seed_project_name))
    error_message = "seed_project_name debe empezar con banorte- y tener como máximo 30 caracteres."
  }
}

variable "billing_account" {
  description = "Cuenta de facturación del proyecto semilla (XXXXXX-XXXXXX-XXXXXX)."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
  }
}

variable "github_repo" {
  description = "Repositorio de GitHub autorizado en Workload Identity Federation (<owner>/<repo>)."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}$", var.github_repo))
    error_message = "github_repo debe tener el formato <owner>/<repo>."
  }
}

variable "billing_admin_members" {
  description = "Miembros con roles/billing.admin en la cuenta de facturación (grp-billing-admins), como group:<correo> o user:<correo>."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for m in var.billing_admin_members : can(regex("^(group|user):[^@ ]+@[^@ ]+$", m))])
    error_message = "Cada miembro debe tener el formato group:<correo> o user:<correo>."
  }
}

variable "region" {
  description = "Región de la llave KMS y del bucket de estado: us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

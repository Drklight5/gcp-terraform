variable "state_bucket" {
  description = "Bucket de estado de Terraform (salida tfstate_bucket de 0-bootstrap)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._-]{1,220}$", var.state_bucket))
    error_message = "state_bucket debe ser un nombre de bucket válido."
  }
}

variable "billing_account" {
  description = "Cuenta de facturación de los proyectos de servicio (XXXXXX-XXXXXX-XXXXXX)."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
  }
}

variable "primary_region" {
  description = "Región primaria de los proveedores: us-central1 o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "primary_region debe ser us-central1 o us-east4."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env lo fija la etapa por proyecto y managed_by a terraform."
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

variable "project_id_suffix" {
  description = "Sufijo opcional (hasta 6 caracteres) para los IDs de proyecto, p. ej. \"a1b2\" da banorte-common-lab-app-a1b2. Útil si un ID ya está tomado."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.project_id_suffix == "" || can(regex("^[a-z0-9]{1,6}$", var.project_id_suffix))
    error_message = "project_id_suffix debe tener 1-6 caracteres: minúsculas o dígitos."
  }
}

variable "deletion_policy" {
  description = "Política de borrado de los proyectos de servicio: PREVENT, ABANDON o DELETE."
  type        = string
  default     = "PREVENT"
  nullable    = false

  validation {
    condition     = contains(["PREVENT", "ABANDON", "DELETE"], var.deletion_policy)
    error_message = "deletion_policy debe ser PREVENT, ABANDON o DELETE."
  }
}

variable "enable_budget" {
  description = "Crea un presupuesto de facturación por proyecto de servicio. Requiere billing.costsManager para sa-tf-projects (0-bootstrap) y billingbudgets.googleapis.com en el proyecto semilla."
  type        = bool
  default     = false
  nullable    = false
}

variable "budget_amount" {
  description = "Monto del presupuesto de cada proyecto (entero, en budget_currency)."
  type        = number
  default     = 1000
  nullable    = false

  validation {
    condition     = try(var.budget_amount > 0 && floor(var.budget_amount) == var.budget_amount, false)
    error_message = "budget_amount debe ser un entero mayor que 0."
  }
}

variable "budget_currency" {
  description = "Moneda del presupuesto (ISO 4217); debe coincidir con la de la cuenta de facturación."
  type        = string
  default     = "MXN"
  nullable    = false

  validation {
    condition     = can(regex("^[A-Z]{3}$", var.budget_currency))
    error_message = "budget_currency debe ser un código ISO 4217 de 3 letras."
  }
}

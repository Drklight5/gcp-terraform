variable "parent" {
  description = "Recurso padre de la llave de etiqueta: organizations/<número> o projects/<id o número>."
  type        = string

  validation {
    condition     = can(regex("^(organizations/[0-9]+|projects/([0-9]+|[a-z][a-z0-9-]{4,28}[a-z0-9]))$", var.parent))
    error_message = "parent debe ser organizations/<número> o projects/<id o número>."
  }
}

variable "network" {
  description = "Red VPC a la que se limita la etiqueta (<proyecto>/<vpc>). null la habilita para todas las VPC de la organización. No se puede cambiar después."
  type        = string
  default     = null

  validation {
    condition     = var.network == null || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]/[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", var.network))
    error_message = "network debe tener el formato <proyecto>/<vpc>."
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

variable "tag_values" {
  description = "Valores de la etiqueta: nombre corto => descripción."
  type        = map(string)
  default = {
    web   = "Servidores web."
    app   = "Servidores de aplicación."
    db    = "Bases de datos."
    admin = "Hosts de administración."
  }
  nullable = false

  validation {
    condition     = length(var.tag_values) > 0
    error_message = "tag_values debe tener al menos un valor."
  }

  validation {
    condition     = alltrue([for name in keys(var.tag_values) : can(regex("^[a-z0-9]([a-z0-9_-]{0,61}[a-z0-9])?$", name))])
    error_message = "Cada nombre debe tener 1-63 caracteres: minúsculas, dígitos, guiones o guiones bajos, empezando y terminando con letra o dígito."
  }

  validation {
    condition     = alltrue([for description in values(var.tag_values) : try(length(description) <= 256, false)])
    error_message = "Cada descripción debe tener como máximo 256 caracteres."
  }
}

variable "access_policy_id" {
  description = "Política de acceso de la organización: ID numérico o accessPolicies/<id>."
  type        = string

  validation {
    condition     = can(regex("^(accessPolicies/)?[0-9]+$", var.access_policy_id))
    error_message = "access_policy_id debe ser numérico o tener el formato accessPolicies/<id>."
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

variable "description" {
  description = "Descripción del perímetro."
  type        = string
  default     = "Perímetro de VPC Service Controls de la landing zone."
}

variable "resources" {
  description = "Proyectos dentro del perímetro, por número: projects/<número>."
  type        = list(string)

  validation {
    condition     = length(var.resources) > 0
    error_message = "El perímetro requiere al menos un proyecto."
  }

  validation {
    condition     = alltrue([for r in var.resources : can(regex("^projects/[0-9]+$", r))])
    error_message = "Cada recurso debe tener el formato projects/<número de proyecto>."
  }
}

variable "restricted_services" {
  description = "Servicios protegidos por el perímetro. Por defecto, las llaves de KMS y los secretos."
  type        = list(string)
  default     = ["cloudkms.googleapis.com", "secretmanager.googleapis.com"]
  nullable    = false

  validation {
    condition     = alltrue([for s in var.restricted_services : can(regex("^[a-z0-9.-]+\\.googleapis\\.com$", s))])
    error_message = "Cada servicio debe tener el formato <servicio>.googleapis.com."
  }
}

variable "access_levels" {
  description = "Niveles de acceso que permiten entrar al perímetro: accessPolicies/<id>/accessLevels/<nombre>."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for a in var.access_levels : can(regex("^accessPolicies/[0-9]+/accessLevels/[A-Za-z][A-Za-z0-9_]*$", a))])
    error_message = "Cada nivel debe tener el formato accessPolicies/<id>/accessLevels/<nombre>."
  }
}

variable "vpc_accessible_services" {
  description = "Servicios accesibles desde las redes VPC del perímetro. null no restringe."
  type = object({
    enable_restriction = optional(bool, true)
    allowed_services   = list(string)
  })
  default = null
}

variable "ingress_policies" {
  description = <<-EOT
    Reglas de entrada. from: quién entra (identities como serviceAccount:/user:/group:, identity_type
    ANY_IDENTITY, ANY_USER_ACCOUNT o ANY_SERVICE_ACCOUNT, o sources con access_level o resource).
    to: qué alcanza (resources: projects/<número> o "*"; operations: servicio y métodos, "*" para todos).
    Ver examples/basic: acceso a las llaves de KMS y los secretos del proyecto common-security.
  EOT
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

  validation {
    condition = alltrue([
      for p in var.ingress_policies : p.from.identity_type == null || contains(["ANY_IDENTITY", "ANY_USER_ACCOUNT", "ANY_SERVICE_ACCOUNT"], coalesce(p.from.identity_type, "x"))
    ])
    error_message = "identity_type debe ser ANY_IDENTITY, ANY_USER_ACCOUNT o ANY_SERVICE_ACCOUNT."
  }

  validation {
    condition = alltrue([
      for p in var.ingress_policies : p.from.identity_type != null || length(p.from.identities) > 0 || length(p.from.sources) > 0
    ])
    error_message = "Cada regla de entrada necesita identity_type, identities o sources."
  }

  validation {
    condition = alltrue(flatten([
      for p in var.ingress_policies : [
        for i in p.from.identities : can(regex("^(serviceAccount|user|group):[^@ ]+@[^@ ]+$", i))
      ]
    ]))
    error_message = "Cada identidad debe tener el formato serviceAccount:<correo>, user:<correo> o group:<correo>."
  }

  validation {
    condition = alltrue(flatten([
      for p in var.ingress_policies : [
        for s in p.from.sources : (s.access_level != null) != (s.resource != null)
      ]
    ]))
    error_message = "Cada source debe tener access_level o resource, no ambos."
  }

  validation {
    condition = alltrue([
      for p in var.ingress_policies : length(p.to.resources) > 0 && alltrue([for r in p.to.resources : r == "*" || can(regex("^projects/[0-9]+$", r))])
    ])
    error_message = "to.resources debe listar projects/<número> o \"*\"."
  }

  validation {
    condition = alltrue([
      for p in var.ingress_policies : length(p.to.operations) > 0 && alltrue([for o in p.to.operations : can(regex("^[a-z0-9.-]+\\.googleapis\\.com$", o.service_name))])
    ])
    error_message = "Cada regla necesita operations con service_name <servicio>.googleapis.com."
  }

  validation {
    condition = alltrue(flatten([
      for p in var.ingress_policies : [
        for o in p.to.operations : [
          for m in o.method_selectors : (m.method != null) != (m.permission != null)
        ]
      ]
    ]))
    error_message = "Cada method_selector debe tener method o permission, no ambos."
  }
}

variable "enforce" {
  description = "false: la configuración queda en dry run (spec) y solo registra violaciones. true: pasa a status y bloquea."
  type        = bool
  default     = false
  nullable    = false
}

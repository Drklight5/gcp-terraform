variable "project_id" {
  description = "Proyecto donde se crean las pruebas de conectividad."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto válido."
  }
}

variable "environment" {
  description = "Entorno: dev, qa, prod o common (pruebas entre entornos y on-premises)."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod", "common"], var.environment)
    error_message = "environment debe ser dev, qa, prod o common."
  }
}

variable "domain" {
  description = "Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>)."
  type        = string
  default     = "net"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "connectivity_tests" {
  description = <<-EOT
    Pruebas de conectividad, por nombre. Cada una tiene origen, destino, puerto y resultado esperado.
    source: instance (projects/<p>/zones/<z>/instances/<vm>) o ip_address (con network). destination: instance, ip_address o fqdn.
    network: projects/<p>/global/networks/<vpc>. expected_result: REACHABLE, UNREACHABLE, AMBIGUOUS o UNDETERMINED.
  EOT
  type = map(object({
    description = optional(string, "")
    protocol    = optional(string, "TCP")
    port        = optional(number)
    source = object({
      instance   = optional(string)
      ip_address = optional(string)
      network    = optional(string)
      project_id = optional(string)
    })
    destination = object({
      instance   = optional(string)
      ip_address = optional(string)
      fqdn       = optional(string)
      network    = optional(string)
      project_id = optional(string)
    })
    expected_result = optional(string, "REACHABLE")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.connectivity_tests) : can(regex("^[a-z]([a-z0-9-]{0,40}[a-z0-9])?$", k))])
    error_message = "Los nombres de connectivity_tests deben tener 1-42 caracteres: minúsculas, dígitos o guiones, empezando con letra."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : contains(["TCP", "UDP", "ICMP"], t.protocol)])
    error_message = "protocol debe ser TCP, UDP o ICMP."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : t.port == null ? true : (t.port >= 1 && t.port <= 65535 && t.port == floor(t.port))])
    error_message = "port debe ser un entero entre 1 y 65535."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : t.protocol != "ICMP" || t.port == null])
    error_message = "ICMP no usa puerto: deja port en null."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : contains(["REACHABLE", "UNREACHABLE", "AMBIGUOUS", "UNDETERMINED"], t.expected_result)])
    error_message = "expected_result debe ser REACHABLE, UNREACHABLE, AMBIGUOUS o UNDETERMINED."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : t.source.instance != null || t.source.ip_address != null])
    error_message = "El origen necesita instance o ip_address."
  }

  validation {
    condition     = alltrue([for t in values(var.connectivity_tests) : t.destination.instance != null || t.destination.ip_address != null || t.destination.fqdn != null])
    error_message = "El destino necesita instance, ip_address o fqdn."
  }

  validation {
    condition = alltrue([
      for t in values(var.connectivity_tests) :
      alltrue([for ip in compact([t.source.ip_address, t.destination.ip_address]) : can(cidrnetmask("${ip}/32"))])
    ])
    error_message = "ip_address debe ser una IPv4 válida."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: env, app, owner, cost_center. managed_by se fuerza a terraform."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir env, app, owner y cost_center."
  }
}

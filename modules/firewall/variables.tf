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

variable "existing_tag_value_ids" {
  description = "IDs de valores de etiqueta que ya existen (tagValues/<número>), por nombre corto: por ejemplo tag_value_ids de 1-org. Con valor, el módulo no crea la llave ni los valores y las políticas usan estos IDs. null = los crea."
  type        = map(string)
  default     = null

  validation {
    condition     = var.existing_tag_value_ids == null || alltrue([for v in values(var.existing_tag_value_ids) : can(regex("^tagValues/[0-9]+$", v))])
    error_message = "Cada ID de existing_tag_value_ids debe tener el formato tagValues/<número>."
  }

  validation {
    condition     = var.existing_tag_value_ids == null || alltrue([for name in keys(var.tag_values) : contains(keys(var.existing_tag_value_ids), name)])
    error_message = "existing_tag_value_ids debe incluir un ID por cada nombre de tag_values."
  }
}

# --- Política jerárquica (organización) ---

variable "enable_hierarchical_policy" {
  description = "Crea la política de firewall jerárquica y la asocia a la organización. Requiere parent = organizations/<número> y una llave de etiqueta de toda la organización (network = null)."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.enable_hierarchical_policy || can(regex("^organizations/[0-9]+$", var.parent))
    error_message = "La política jerárquica se asocia a la organización: parent debe ser organizations/<número>."
  }

  validation {
    condition     = !var.enable_hierarchical_policy || var.network == null
    error_message = "Las políticas jerárquicas solo admiten etiquetas de toda la organización: deja network en null."
  }
}

variable "hierarchical_default_action" {
  description = "Acción de la regla final de entrada de la política jerárquica: deny (por defecto) o goto_next. Con deny, ninguna regla de la política de red de la VPC puede permitir la entrada; usa goto_next para delegarla."
  type        = string
  default     = "deny"
  nullable    = false

  validation {
    condition     = contains(["deny", "goto_next"], var.hierarchical_default_action)
    error_message = "hierarchical_default_action debe ser deny o goto_next."
  }
}

variable "health_check_ports" {
  description = "Puertos TCP que pueden consultar los health checks de Google (35.191.0.0/16 y 130.211.0.0/22)."
  type        = list(string)
  default     = ["80", "443"]
  nullable    = false

  validation {
    condition     = length(var.health_check_ports) > 0 && alltrue([for p in var.health_check_ports : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", p))])
    error_message = "health_check_ports debe tener al menos un puerto o rango (ej. 443 o 8000-8100)."
  }
}

variable "iap_target_tags" {
  description = "Valores de tag_values a los que Identity-Aware Proxy puede administrar por SSH (22) y RDP (3389). Vacío = todas las VM de la organización."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for t in var.iap_target_tags : contains(keys(var.tag_values), t)])
    error_message = "Cada valor de iap_target_tags debe existir en tag_values."
  }
}

variable "onprem_cidrs" {
  description = "CIDRs on-premises que pueden llegar a onprem_allowed_tags."
  type        = list(string)
  default     = ["192.168.0.0/16"]
  nullable    = false

  validation {
    condition     = alltrue([for c in var.onprem_cidrs : can(cidrnetmask(c))])
    error_message = "Cada elemento de onprem_cidrs debe ser un CIDR IPv4 válido."
  }
}

variable "onprem_allowed_tags" {
  description = "Valores de tag_values que reciben tráfico desde onprem_cidrs. Vacío = no se crea la regla."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for t in var.onprem_allowed_tags : contains(keys(var.tag_values), t)])
    error_message = "Cada valor de onprem_allowed_tags debe existir en tag_values."
  }
}

variable "onprem_allowed_ports" {
  description = "Puertos TCP permitidos desde onprem_cidrs hacia onprem_allowed_tags."
  type        = list(string)
  default     = ["80", "443"]
  nullable    = false

  validation {
    condition     = length(var.onprem_allowed_ports) > 0 && alltrue([for p in var.onprem_allowed_ports : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", p))])
    error_message = "onprem_allowed_ports debe tener al menos un puerto o rango (ej. 443 o 8000-8100)."
  }
}

# --- Política de red (una VPC) ---

variable "enable_network_policy" {
  description = "Crea la política de firewall de red de la VPC, sus reglas y su asociación. Requiere project_id y network_id."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.enable_network_policy || (var.project_id != null && var.network_id != null)
    error_message = "enable_network_policy requiere project_id y network_id."
  }
}

variable "project_id" {
  description = "Proyecto de la VPC donde vive la política de red. Solo se usa con enable_network_policy."
  type        = string
  default     = null

  validation {
    condition     = var.project_id == null || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto válido."
  }
}

variable "network_id" {
  description = "VPC a la que se asocia la política de red: projects/<proyecto>/global/networks/<vpc>. Solo se usa con enable_network_policy."
  type        = string
  default     = null

  validation {
    condition     = var.network_id == null || can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/global/networks/[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", var.network_id))
    error_message = "network_id debe tener el formato projects/<proyecto>/global/networks/<vpc>."
  }
}

variable "network_rules" {
  description = <<-EOT
    Reglas de la política de red por etiqueta segura, por nombre. Prioridad entre 1000 y 58999.
    INGRESS: origen = source_tags y/o ip_ranges. EGRESS: destino = ip_ranges (las etiquetas no sirven como destino).
    target_tags son valores de tag_values; vacío = todas las VM de la VPC.
  EOT
  type = map(object({
    description = optional(string, "")
    direction   = optional(string, "INGRESS")
    action      = optional(string, "allow")
    priority    = number
    source_tags = optional(list(string), [])
    target_tags = optional(list(string), [])
    ip_ranges   = optional(list(string), [])
    protocol    = optional(string, "tcp")
    ports       = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.network_rules) : can(regex("^[a-z]([a-z0-9-]{0,61}[a-z0-9])?$", k))])
    error_message = "Los nombres de network_rules deben tener 1-63 caracteres: minúsculas, dígitos o guiones, empezando con letra."
  }

  validation {
    condition     = alltrue([for r in values(var.network_rules) : contains(["INGRESS", "EGRESS"], r.direction) && contains(["allow", "deny"], r.action)])
    error_message = "direction debe ser INGRESS o EGRESS, y action allow o deny."
  }

  validation {
    condition     = alltrue([for r in values(var.network_rules) : r.priority >= 1000 && r.priority <= 58999 && r.priority == floor(r.priority)])
    error_message = "priority debe ser un entero entre 1000 y 58999 (el resto está reservado a las reglas de salida del módulo)."
  }

  validation {
    condition = alltrue([
      for r in values(var.network_rules) :
      r.direction == "INGRESS" ? (length(r.source_tags) + length(r.ip_ranges) > 0) : (length(r.source_tags) == 0 && length(r.ip_ranges) > 0)
    ])
    error_message = "INGRESS necesita source_tags o ip_ranges; EGRESS necesita ip_ranges y no admite source_tags."
  }

  validation {
    condition     = alltrue([for r in values(var.network_rules) : alltrue([for t in concat(r.source_tags, r.target_tags) : contains(keys(var.tag_values), t)])])
    error_message = "source_tags y target_tags deben existir en tag_values."
  }

  validation {
    condition     = alltrue([for r in values(var.network_rules) : contains(["tcp", "udp", "icmp", "all"], r.protocol) && (r.protocol == "tcp" || r.protocol == "udp" || length(r.ports) == 0)])
    error_message = "protocol debe ser tcp, udp, icmp o all; solo tcp y udp admiten ports."
  }

  validation {
    condition     = alltrue([for r in values(var.network_rules) : alltrue([for c in r.ip_ranges : can(cidrnetmask(c))])])
    error_message = "Cada elemento de ip_ranges debe ser un CIDR IPv4 válido."
  }
}

variable "egress_allowed_fqdns" {
  description = "FQDN exactos a los que la política de red permite salida (sin ellos no se crea la regla egress-allow-fqdns). No admite comodines: Google Cloud rechaza '*' en dest_fqdns; las APIs de Google salen por google_apis_cidrs. Cualquier otra salida se niega."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for f in var.egress_allowed_fqdns : !strcontains(f, "*")])
    error_message = "egress_allowed_fqdns no admite comodines ('*'): Google Cloud los rechaza en dest_fqdns al aplicar. Usa el FQDN exacto; las APIs de Google ya salen por google_apis_cidrs."
  }

  validation {
    condition     = alltrue([for f in var.egress_allowed_fqdns : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,}\\.?$", f))])
    error_message = "Cada FQDN debe ser un nombre de dominio exacto en minúsculas (ej. api.example.com)."
  }
}

variable "egress_allowed_ports" {
  description = "Puertos TCP permitidos hacia egress_allowed_fqdns."
  type        = list(string)
  default     = ["443"]
  nullable    = false

  validation {
    condition     = length(var.egress_allowed_ports) > 0 && alltrue([for p in var.egress_allowed_ports : can(regex("^[0-9]{1,5}(-[0-9]{1,5})?$", p))])
    error_message = "egress_allowed_ports debe tener al menos un puerto o rango (ej. 443 o 8000-8100)."
  }
}

variable "internal_cidrs" {
  description = "CIDRs internos (VPC y on-premises) a los que se permite salida antes de la regla que niega el resto. Por defecto, RFC 1918. Vacío = no se crea la regla."
  type        = list(string)
  default     = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  nullable    = false

  validation {
    condition     = alltrue([for c in var.internal_cidrs : can(cidrnetmask(c))])
    error_message = "Cada elemento de internal_cidrs debe ser un CIDR IPv4 válido."
  }
}

variable "google_apis_cidrs" {
  description = "CIDRs de las APIs de Google a los que la política de red permite salida por 443 (Private Google Access). Por defecto restricted.googleapis.com (199.36.153.4/30). Vacío = no se crea la regla y la negación final bloquea las APIs."
  type        = list(string)
  default     = ["199.36.153.4/30"]
  nullable    = false

  validation {
    condition     = alltrue([for c in var.google_apis_cidrs : can(cidrnetmask(c))])
    error_message = "Cada elemento de google_apis_cidrs debe ser un CIDR IPv4 válido."
  }
}

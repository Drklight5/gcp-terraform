variable "project_id" {
  description = "ID del proyecto donde se crean los balanceadores (el de aplicación)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto GCP válido."
  }
}

variable "environment" {
  description = "Entorno: dev, qa o prod."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment debe ser dev, qa o prod."
  }
}

variable "domain" {
  description = "Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-lb)."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "region" {
  description = "Región del balanceador interno y de los NEG serverless: us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "enable_external" {
  description = "Crea el balanceador HTTPS global (IP global, proxy, URL map y regla de reenvío)."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_internal" {
  description = "Crea además un balanceador de aplicaciones interno regional (INTERNAL_MANAGED). Requiere una subred proxy-only (REGIONAL_MANAGED_PROXY) en la VPC y reglas de firewall desde ella hacia los backends."
  type        = bool
  default     = false
  nullable    = false
}

variable "ssl_mode" {
  description = "Certificado del balanceador: self_signed (generado con el proveedor tls; para demos sin dominio) o managed (certificado administrado por Google; requiere domains reales con DNS apuntando a la IP). El balanceador interno siempre usa un certificado autofirmado regional."
  type        = string
  default     = "self_signed"
  nullable    = false

  validation {
    condition     = contains(["self_signed", "managed"], var.ssl_mode)
    error_message = "ssl_mode debe ser self_signed o managed."
  }
}

variable "domains" {
  description = "Nombres DNS del certificado. Con managed deben ser dominios reales; con self_signed se usan como CN y SAN."
  type        = list(string)
  default     = ["demo.banorte.local"]
  nullable    = false

  validation {
    condition     = length(var.domains) >= 1 && alltrue([for d in var.domains : can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.])+[a-z]{2,63}$", d))])
    error_message = "domains debe tener al menos un nombre DNS válido en minúsculas."
  }
}

variable "certificate_validity_hours" {
  description = "Vigencia del certificado autofirmado, en horas."
  type        = number
  default     = 2160
  nullable    = false

  validation {
    condition     = var.certificate_validity_hours >= 24 && var.certificate_validity_hours <= 8760
    error_message = "certificate_validity_hours debe estar entre 24 y 8760."
  }
}

variable "backends" {
  description = <<-EOT
    Backends por nombre corto.
    - group: ID del NEG serverless (Cloud Run) o URL del grupo de instancias administrado.
    - serverless: true si group es un NEG serverless (no lleva health check ni modo de balanceo).
    - port_name: puerto con nombre del grupo de instancias (solo si no es serverless).
    - health_check: puerto y ruta del health check (solo si no es serverless).
    - paths: rutas del URL map que van a este backend; vacío = solo es el backend por defecto, si lo es.
  EOT
  type = map(object({
    group      = string
    serverless = optional(bool, false)
    port_name  = optional(string, "http")
    health_check = optional(object({
      port         = optional(number, 80)
      request_path = optional(string, "/")
    }), {})
    paths = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in keys(var.backends) : can(regex("^[a-z]([a-z0-9-]{0,22}[a-z0-9])?$", k))])
    error_message = "Los nombres de backends deben tener 1-24 caracteres: minúsculas, dígitos o guiones, empezando con letra."
  }

  validation {
    condition     = alltrue([for b in values(var.backends) : alltrue([for p in b.paths : startswith(p, "/")])])
    error_message = "Cada ruta de paths debe empezar con /."
  }

  validation {
    condition     = length(var.backends) > 0 || !(var.enable_external || var.enable_internal)
    error_message = "Con un balanceador activo, backends debe tener al menos un elemento."
  }
}

variable "default_backend" {
  description = "Nombre (clave de backends) del backend que recibe lo que no coincide con ninguna ruta."
  type        = string
  default     = null

  validation {
    condition     = var.default_backend == null ? length(var.backends) == 0 || !(var.enable_external || var.enable_internal) : contains(keys(var.backends), var.default_backend)
    error_message = "default_backend es obligatorio con un balanceador activo y debe ser una clave de backends."
  }
}

variable "security_policy_id" {
  description = "ID de la política de Cloud Armor (modules/cloud-armor) que se adjunta a los backend services del balanceador global. null = sin política."
  type        = string
  default     = null
}

variable "enable_http_redirect" {
  description = "Publica el puerto 80 del balanceador global solo para redirigir a HTTPS."
  type        = bool
  default     = true
  nullable    = false
}

variable "network_id" {
  description = "VPC (projects/<host>/global/networks/<vpc>) del balanceador interno. Obligatoria con enable_internal."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_internal || var.network_id != null
    error_message = "network_id es obligatorio con enable_internal."
  }
}

variable "subnetwork_id" {
  description = "Subred de aplicación (projects/<host>/regions/<región>/subnetworks/<subred>) donde vive la IP del balanceador interno. Obligatoria con enable_internal."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_internal || var.subnetwork_id != null
    error_message = "subnetwork_id es obligatorio con enable_internal."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. El módulo agrega env y managed_by = terraform."
  type        = map(string)

  validation {
    condition     = alltrue([for k in ["app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir app, owner y cost_center."
  }
}

variable "project_id" {
  description = "Proyecto donde viven los canales, las alertas, el uptime check y el dashboard. Las alertas solo ven las métricas de este proyecto: la de VPN va en el que tiene los túneles."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id debe ser un ID de proyecto GCP válido."
  }
}

variable "environment" {
  description = "Entorno: dev, qa, prod o common (alertas de organización)."
  type        = string

  validation {
    condition     = contains(["dev", "qa", "prod", "common"], var.environment)
    error_message = "environment debe ser dev, qa, prod o common."
  }
}

variable "domain" {
  description = "Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>)."
  type        = string
  default     = "obs"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "workload_domain" {
  description = "Dominio con el que la etapa 5 nombra sus recursos (banorte-<entorno>-<dominio>-gke, -mig, -pg). Sirve para filtrar las métricas de cada entorno cuando varios comparten proyecto."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.workload_domain))
    error_message = "workload_domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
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

variable "notification_emails" {
  description = "Correos que reciben las alertas (un canal por correo). Vacío = las alertas se crean sin canal. Slack no se configura aquí: se agrega a mano en la consola para no guardar su token en el estado."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for e in var.notification_emails : can(regex("^[^@ ]+@[^@ ]+[.][^@ ]+$", e))])
    error_message = "Cada elemento de notification_emails debe ser un correo válido."
  }
}

# ---------------------------------------------------------------------------
# Qué alertas se crean
# ---------------------------------------------------------------------------
variable "enable_mig_alerts" {
  description = "Alerta de CPU alta en las VM de la MIG (banorte-<entorno>-<workload_domain>-*)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_gke_alerts" {
  description = "Alerta de CPU alta en los nodos del clúster banorte-<entorno>-<workload_domain>-gke."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_sql_alerts" {
  description = "Alertas de Cloud SQL caída y de réplica atrasada (instancias banorte-<entorno>-<workload_domain>-*)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_vpn_alerts" {
  description = "Alerta de túnel de VPN caído. El proyecto debe ser el que tiene los túneles."
  type        = bool
  default     = false
  nullable    = false
}

variable "vpn_tunnel_name_regex" {
  description = "Expresión regular (completa) de los nombres de túnel a vigilar."
  type        = string
  default     = "banorte-.*-net-vpntun-.*"
}

variable "enable_lb_alerts" {
  description = "Alerta de errores 5xx en el balanceador global. Requiere lb_url_map_name."
  type        = bool
  default     = false
  nullable    = false
}

variable "lb_url_map_name" {
  description = "Nombre del URL map del balanceador global (salida external_url_map_name de modules/load-balancer)."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_lb_alerts || var.lb_url_map_name != null
    error_message = "lb_url_map_name es obligatorio con enable_lb_alerts."
  }
}

variable "enable_armor_alerts" {
  description = "Alerta de bloqueos de Cloud Armor, con una métrica basada en logs. Requiere armor_policy_name."
  type        = bool
  default     = false
  nullable    = false
}

variable "armor_policy_name" {
  description = "Nombre de la política de Cloud Armor (salida name de modules/cloud-armor)."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_armor_alerts || var.armor_policy_name != null
    error_message = "armor_policy_name es obligatorio con enable_armor_alerts."
  }
}

variable "enable_uptime_check" {
  description = "Uptime check HTTPS contra el balanceador, con su alerta. Requiere uptime_host."
  type        = bool
  default     = false
  nullable    = false
}

variable "uptime_host" {
  description = "IP o nombre del balanceador al que apunta el uptime check."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_uptime_check || var.uptime_host != null
    error_message = "uptime_host es obligatorio con enable_uptime_check."
  }
}

variable "uptime_path" {
  description = "Ruta que consulta el uptime check."
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.uptime_path, "/")
    error_message = "uptime_path debe empezar con /."
  }
}

variable "uptime_period" {
  description = "Cada cuánto se ejecuta el uptime check: 60s, 300s, 600s o 900s."
  type        = string
  default     = "300s"

  validation {
    condition     = contains(["60s", "300s", "600s", "900s"], var.uptime_period)
    error_message = "uptime_period debe ser 60s, 300s, 600s o 900s."
  }
}

variable "uptime_validate_ssl" {
  description = "Valida el certificado del balanceador. Con el autofirmado de la demo debe ser false."
  type        = bool
  default     = false
  nullable    = false
}

variable "thresholds" {
  description = "Umbrales de las alertas: cpu (fracción 0-1) sostenida cpu_duration_sec; replica_lag_sec; lb_5xx_count y armor_blocks_count por ventana de cinco minutos."
  type = object({
    cpu                = optional(number, 0.8)
    cpu_duration_sec   = optional(number, 600)
    replica_lag_sec    = optional(number, 300)
    lb_5xx_count       = optional(number, 10)
    armor_blocks_count = optional(number, 50)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.thresholds.cpu > 0 && var.thresholds.cpu <= 1 && var.thresholds.cpu_duration_sec >= 60
    error_message = "thresholds.cpu debe estar entre 0 y 1 y cpu_duration_sec ser al menos 60."
  }

  validation {
    condition     = var.thresholds.replica_lag_sec >= 1 && var.thresholds.lb_5xx_count >= 1 && var.thresholds.armor_blocks_count >= 1
    error_message = "replica_lag_sec, lb_5xx_count y armor_blocks_count deben ser al menos 1."
  }
}

variable "enable_dashboard" {
  description = "Crea el dashboard base con los gráficos de lo que esté activo."
  type        = bool
  default     = true
  nullable    = false
}

# ---------------------------------------------------------------------------
# Organización: cambios de recursos (Cloud Asset Inventory) y hallazgos de SCC
# ---------------------------------------------------------------------------
variable "org_id" {
  description = "ID numérico de la organización. Obligatorio con enable_asset_feed o enable_scc_notification."
  type        = string
  default     = null

  validation {
    condition     = var.org_id == null || can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id debe ser numérico."
  }

  validation {
    condition     = var.org_id != null || !(var.enable_asset_feed || var.enable_scc_notification)
    error_message = "org_id es obligatorio con enable_asset_feed o enable_scc_notification."
  }
}

variable "pubsub_project_id" {
  description = "Proyecto de los temas de Pub/Sub (el de logging). Por defecto, project_id."
  type        = string
  default     = null
}

variable "pubsub_kms_key_id" {
  description = "Llave CMEK de los temas de Pub/Sub. null = cifrado administrado por Google (1-org corre antes que 2-security y aún no hay llave)."
  type        = string
  default     = null
}

variable "enable_asset_feed" {
  description = "Feed de Cloud Asset Inventory de la organización hacia un tema de Pub/Sub, para enterarse de los cambios."
  type        = bool
  default     = false
  nullable    = false
}

variable "asset_feed_asset_types" {
  description = "Tipos de recurso del feed (expresiones regulares admitidas)."
  type        = list(string)
  default = [
    "compute.googleapis.com/Firewall",
    "compute.googleapis.com/Network",
    "compute.googleapis.com/Subnetwork",
    "cloudresourcemanager.googleapis.com/Project",
    "iam.googleapis.com/ServiceAccount",
  ]
  nullable = false

  validation {
    condition     = length(var.asset_feed_asset_types) > 0
    error_message = "asset_feed_asset_types no puede estar vacío."
  }
}

variable "asset_feed_content_type" {
  description = "Contenido del feed: RESOURCE, IAM_POLICY, ORG_POLICY o ACCESS_POLICY."
  type        = string
  default     = "RESOURCE"

  validation {
    condition     = contains(["RESOURCE", "IAM_POLICY", "ORG_POLICY", "ACCESS_POLICY"], var.asset_feed_content_type)
    error_message = "asset_feed_content_type debe ser RESOURCE, IAM_POLICY, ORG_POLICY o ACCESS_POLICY."
  }
}

variable "enable_scc_notification" {
  description = "Notificación de hallazgos de Security Command Center hacia un tema de Pub/Sub. Requiere SCC activado en la organización."
  type        = bool
  default     = false
  nullable    = false
}

variable "scc_filter" {
  description = "Filtro de los hallazgos que se notifican."
  type        = string
  default     = "state=\"ACTIVE\" AND (severity=\"HIGH\" OR severity=\"CRITICAL\")"
}

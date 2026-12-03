variable "org_id" {
  description = "ID numérico de la organización."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{6,20}$", var.org_id))
    error_message = "org_id debe ser numérico."
  }
}

variable "billing_account" {
  description = "Cuenta de facturación de los proyectos (XXXXXX-XXXXXX-XXXXXX)."
  type        = string

  validation {
    condition     = can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "billing_account debe tener el formato XXXXXX-XXXXXX-XXXXXX (hexadecimal en mayúsculas)."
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
  description = "Región primaria: us-central1 o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "primary_region debe ser us-central1 o us-east4."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env se fija por proyecto y managed_by a terraform."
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

variable "project_layout" {
  description = "Disposición de proyectos: \"single\" crea solo banorte-common-lab (laboratorio; sin aislamiento entre entornos ni Shared VPC) y \"full\" crea los siete (common-net-hub, common-logging, common-security, common-backup y un net-spoke por entorno). Cambiarla después recrea proyectos."
  type        = string
  default     = "single"

  validation {
    condition     = contains(["single", "full"], var.project_layout)
    error_message = "project_layout debe ser single o full."
  }
}

variable "project_id_suffix" {
  description = "Sufijo opcional (hasta 6 caracteres) para los IDs de proyecto, p. ej. \"a1b2\" da banorte-common-logging-a1b2. Útil si un ID ya está tomado."
  type        = string
  default     = ""
  nullable    = false

  validation {
    condition     = var.project_id_suffix == "" || can(regex("^[a-z0-9]{1,6}$", var.project_id_suffix))
    error_message = "project_id_suffix debe tener 1-6 caracteres: minúsculas o dígitos."
  }
}

variable "log_retention_days" {
  description = "Días de retención del bucket de logs de auditoría (1 a 3650). Más de 30 tiene costo."
  type        = number
  default     = 30

  validation {
    condition     = try(var.log_retention_days >= 1 && var.log_retention_days <= 3650 && floor(var.log_retention_days) == var.log_retention_days, false)
    error_message = "log_retention_days debe ser un entero entre 1 y 3650."
  }
}

variable "log_bucket_locked" {
  description = "Bloquea el bucket de logs de auditoría. IRREVERSIBLE: no se puede cambiar la retención ni borrar el bucket mientras tenga logs."
  type        = bool
  default     = false
  nullable    = false
}

variable "org_policies" {
  description = "Políticas de organización a aplicar. false omite la política (en un laboratorio, para no afectar otros proyectos). iam.disableServiceAccountKeyCreation (legacy) y storage.uniformBucketLevelAccess ya estaban activas en la organización y se mantienen siempre."
  type = object({
    vm_external_ip_access    = optional(bool, true)
    disable_sa_key_creation  = optional(bool, true)
    resource_locations       = optional(bool, true)
    public_access_prevention = optional(bool, true)
    require_shielded_vm      = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "enable_domain_restriction" {
  description = "Restringe quién puede recibir roles IAM (iam.managed.allowedPolicyMembers). La organización es independiente (sin Cloud Identity ni ID de cliente): se permiten los miembros de la organización y los de iam_groups y domain_restriction_members. Activarla puede bloquear a quien no esté listado."
  type        = bool
  default     = false
  nullable    = false
}

variable "domain_restriction_members" {
  description = "Miembros adicionales permitidos si enable_domain_restriction = true (user:<correo>, group:<correo>). Incluye a quien ejecuta Terraform."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for m in var.domain_restriction_members : can(regex("^(user|group|serviceAccount):[^@ ]+@[^@ ]+$", m))])
    error_message = "Cada miembro debe tener el formato user:<correo>, group:<correo> o serviceAccount:<correo>."
  }
}

variable "iam_groups" {
  description = "Los seis grupos de la landing zone. Cada uno recibe `email` (Grupo de Google, p. ej. @googlegroups.com) o, si IAM no lo acepta, `users`: lista de correos que reciben los roles directamente (tiene prioridad sobre email). Claves: grp-org-admins, grp-network-admins, grp-security-admins, grp-devs, grp-auditores, grp-billing-admins."
  type = map(object({
    email = optional(string)
    users = optional(list(string), [])
  }))
  # El plan y los logs no muestran los correos.
  sensitive = true

  validation {
    condition = toset(keys(var.iam_groups)) == toset([
      "grp-org-admins", "grp-network-admins", "grp-security-admins",
      "grp-devs", "grp-auditores", "grp-billing-admins",
    ])
    error_message = "iam_groups debe tener exactamente las claves grp-org-admins, grp-network-admins, grp-security-admins, grp-devs, grp-auditores y grp-billing-admins."
  }

  validation {
    condition = alltrue([
      for g in values(var.iam_groups) : g.email != null || length(g.users) > 0
    ])
    error_message = "Cada grupo necesita email o al menos un usuario en users."
  }

  validation {
    condition = alltrue([
      for g in values(var.iam_groups) : (g.email == null || can(regex("^[^@ ]+@[^@ ]+$", coalesce(g.email, "x"))))
      && alltrue([for u in g.users : can(regex("^[^@ ]+@[^@ ]+$", u))])
    ])
    error_message = "Los correos deben tener el formato nombre@dominio."
  }
}

variable "enable_shared_vpc_host" {
  description = "Habilita Shared VPC en el proyecto host (banorte-common-lab con single; los tres net-spoke con full) y permite a sa-tf-projects otorgar, solo sobre el host, los roles de Shared VPC. Va en 1-org porque GCP no deja deshabilitar un host con proyectos de servicio adjuntos y la etapa 3 se apaga."
  type        = bool
  default     = true
  nullable    = false
}

variable "alert_emails" {
  description = "Correos que reciben las alertas de la organización (túnel de VPN caído). Vacío = las alertas se crean sin canal."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "enable_asset_feed" {
  description = "Feed de Cloud Asset Inventory de la organización hacia un tema de Pub/Sub en el proyecto de logging. Requiere roles/cloudasset.owner para sa-tf-org (0-bootstrap)."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_scc_notification" {
  description = "Notificación de hallazgos de Security Command Center (HIGH y CRITICAL) hacia un tema de Pub/Sub en el proyecto de logging. Requiere SCC activado en la organización y roles/securitycenter.notificationConfigEditor para sa-tf-org (0-bootstrap)."
  type        = bool
  default     = false
  nullable    = false
}

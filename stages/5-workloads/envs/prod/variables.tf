variable "state_bucket" {
  type        = string
  description = "Bucket de estado del proyecto semilla, donde están los estados de 2-security, 3-networks y 4-projects."
}

variable "seed_project_id" {
  type        = string
  description = "Proyecto semilla: proyecto de cuota y de facturación de las APIs (user_project_override)."
}

variable "environment" {
  type        = string
  description = "Entorno de esta raíz. Los workflows lo pasan como TF_VAR_environment; aquí solo se admite prod."

  validation {
    condition     = var.environment == "prod"
    error_message = "Esta raíz es de prod: environment debe ser prod."
  }
}

variable "primary_region" {
  type        = string
  description = "Región primaria (us-central1)."
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "dr_region" {
  type        = string
  description = "Región de DR (us-east4): réplica de Cloud SQL."
  default     = "us-east4"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.dr_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env se fija a prod y managed_by a terraform."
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

variable "kms_key_names" {
  description = "Llave de 2-security (clave de kms_key_ids) que cifra Cloud Run y Memorystore. Por defecto usan las existentes secrets (Cloud Run) y storage (Memorystore), porque 2-security aún no crea run ni redis; cuando las cree, cambiar a run y redis."
  type = object({
    run   = optional(string, "secrets")
    redis = optional(string, "storage")
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for k in [var.kms_key_names.run, var.kms_key_names.redis] : contains(["run", "redis", "sql", "storage", "filestore", "pd", "gke", "secrets"], k)])
    error_message = "kms_key_names debe nombrar una llave de 2-security: run, redis, sql, storage, filestore, pd, gke o secrets."
  }
}

variable "deletion_protection" {
  description = "Protección contra borrado de GKE, Cloud Run, Cloud SQL, Memorystore y Filestore; con false también se puede borrar el bucket con objetos. prod: protegido por defecto."
  type        = bool
  default     = true
  nullable    = false
}

# ---------------------------------------------------------------------------
# Qué se crea. Lo caro (GKE y Filestore) se activa con enable_*.
# ---------------------------------------------------------------------------
variable "enable_gke" {
  description = "Crea el clúster GKE y su política de Binary Authorization."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_mig" {
  description = "Crea el grupo de instancias administrado (VM sin IP pública)."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_cloud_run" {
  description = "Crea el servicio de Cloud Run y su NEG serverless."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_cloud_sql" {
  description = "Crea la instancia de Cloud SQL (PostgreSQL) con IP privada. Lee la contraseña de Secret Manager."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_memorystore" {
  description = "Crea la instancia de Memorystore (Redis)."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_filestore" {
  description = "Crea la instancia de Filestore (mínimo 1 TiB en BASIC_HDD): costosa."
  type        = bool
  default     = false
  nullable    = false
}

variable "enable_storage" {
  description = "Crea el bucket de datos."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_cloud_armor" {
  description = "Crea la política de Cloud Armor y la adjunta al balanceador global."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_external_lb" {
  description = "Crea el balanceador HTTPS global."
  type        = bool
  default     = true
  nullable    = false
}

variable "enable_internal_lb" {
  description = "Crea además el balanceador interno regional. Requiere en la etapa 3 una subred proxy-only y reglas de firewall desde ella (ver README del módulo load-balancer)."
  type        = bool
  default     = false
  nullable    = false
}

# ---------------------------------------------------------------------------
# GKE
# ---------------------------------------------------------------------------
variable "gke_node_pools" {
  description = "Node pool del clúster por nombre. modules/gke admite un solo pool."
  type = map(object({
    machine_type   = optional(string, "e2-medium")
    disk_size_gb   = optional(number, 30)
    node_count     = optional(number, 1)
    min_node_count = optional(number, 1)
    max_node_count = optional(number, 1)
  }))
  default = {
    default = {
      machine_type   = "e2-medium"
      disk_size_gb   = 30
      node_count     = 1
      min_node_count = 1
      max_node_count = 2
    }
  }
  nullable = false

  validation {
    condition     = length(var.gke_node_pools) == 1
    error_message = "modules/gke admite un solo node pool: gke_node_pools debe tener exactamente un elemento."
  }
}

variable "gke_regional" {
  description = "true: clúster regional (nodos en tres zonas; node_count es por zona). false: zonal en gke_zone."
  type        = bool
  default     = true
  nullable    = false
}

variable "gke_zone" {
  description = "Zona del clúster zonal."
  type        = string
  default     = "us-central1-a"

  validation {
    condition     = can(regex("^(us-central1|us-east4)-[a-z]$", var.gke_zone))
    error_message = "gke_zone debe ser una zona de us-central1 o us-east4."
  }
}

variable "gke_master_cidr" {
  description = "/28 del plano de control (privado). Plan de rangos: dev 172.16.0.0/28, qa 172.16.0.16/28, prod 172.16.0.32/28; no choca con 10.x ni con 192.168."
  type        = string
  default     = "172.16.0.32/28"

  validation {
    condition     = can(cidrhost(var.gke_master_cidr, 0)) && endswith(var.gke_master_cidr, "/28")
    error_message = "gke_master_cidr debe ser un CIDR /28 válido."
  }
}

variable "gke_master_authorized_networks" {
  description = "Redes que llegan al plano de control además de la subred de aplicación (cidr_block y display_name)."
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  default  = []
  nullable = false
}

variable "gke_backup_retain_days" {
  description = "Días que se conserva cada respaldo de Backup for GKE (plan diario)."
  type        = number
  default     = 30

  validation {
    condition     = try(var.gke_backup_retain_days >= 1 && floor(var.gke_backup_retain_days) == var.gke_backup_retain_days, false)
    error_message = "gke_backup_retain_days debe ser un entero de al menos 1."
  }
}

variable "enable_gke_backup_plan" {
  description = "Crea el plan de Backup for GKE del clúster."
  type        = bool
  default     = true
  nullable    = false
}

variable "binauthz_allowed_image_patterns" {
  description = "Patrones de imagen que Binary Authorization permite además de las de sistema de GKE y las del Artifact Registry del proyecto."
  type        = list(string)
  default     = []
  nullable    = false
}

# ---------------------------------------------------------------------------
# MIG
# ---------------------------------------------------------------------------
variable "mig_machine_type" {
  description = "Tipo de máquina de la MIG."
  type        = string
  default     = "e2-small"
}

variable "mig_min_replicas" {
  description = "Mínimo de instancias de la MIG."
  type        = number
  default     = 2
}

variable "mig_max_replicas" {
  description = "Máximo de instancias de la MIG."
  type        = number
  default     = 3
}

variable "mig_startup_script" {
  description = "Script de arranque de las VM. Por defecto sirve una página con python3 en el puerto 80 (el de la MIG y su health check)."
  type        = string
  default     = <<-EOT
    #!/bin/bash
    mkdir -p /srv/www/vm
    echo "banorte-prod: ok" > /srv/www/index.html
    echo "banorte-prod: mig ok" > /srv/www/vm/index.html
    nohup python3 -m http.server 80 --directory /srv/www > /var/log/http.log 2>&1 &
  EOT
}

# ---------------------------------------------------------------------------
# Cloud Run
# ---------------------------------------------------------------------------
variable "cloud_run_image" {
  description = "Imagen del servicio. La de ejemplo de Google sirve para el hito; en uso real, una del Artifact Registry del proyecto."
  type        = string
  default     = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "cloud_run_min_instances" {
  description = "Instancias mínimas de Cloud Run."
  type        = number
  default     = 0
}

variable "cloud_run_max_instances" {
  description = "Instancias máximas de Cloud Run."
  type        = number
  default     = 5
}

variable "cloud_run_allow_public_invoker" {
  description = "Da roles/run.invoker a allUsers para que el balanceador pueda invocar el servicio sin IAP. El ingreso sigue limitado al balanceador interno/global; la protección es Cloud Armor. Si una política de la organización impide allUsers, poner false."
  type        = bool
  default     = true
  nullable    = false
}

# ---------------------------------------------------------------------------
# Cloud SQL
# ---------------------------------------------------------------------------
variable "sql_database_version" {
  description = "Versión de PostgreSQL. Si GCP no ofrece POSTGRES_18 en la región, el apply lo dirá: bajar a POSTGRES_17."
  type        = string
  default     = "POSTGRES_18"
}

variable "sql_tier" {
  description = "Tipo de máquina de Cloud SQL (p. ej. db-custom-1-3840)."
  type        = string
  default     = "db-custom-2-7680"

  validation {
    condition     = can(regex("^db-(custom-[0-9]+-[0-9]+|g1-small|f1-micro|perf-optimized-N-[0-9]+)$", var.sql_tier))
    error_message = "sql_tier debe ser db-custom-<vCPU>-<MB>, db-g1-small, db-f1-micro o db-perf-optimized-N-<vCPU>."
  }
}

variable "sql_availability_type" {
  description = "ZONAL o REGIONAL (alta disponibilidad)."
  type        = string
  default     = "REGIONAL"

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.sql_availability_type)
    error_message = "sql_availability_type debe ser ZONAL o REGIONAL."
  }
}

variable "sql_disk_size_gb" {
  description = "Disco inicial de Cloud SQL en GB."
  type        = number
  default     = 10
}

variable "sql_ssl_mode" {
  description = "ssl_mode de Cloud SQL. Con TRUSTED_CLIENT_CERTIFICATE_REQUIRED hay que conectar con el Cloud SQL Auth Proxy o los conectores; ENCRYPTED_ONLY exige TLS sin certificado de cliente."
  type        = string
  default     = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"

  validation {
    condition     = contains(["ENCRYPTED_ONLY", "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"], var.sql_ssl_mode)
    error_message = "sql_ssl_mode debe ser ENCRYPTED_ONLY o TRUSTED_CLIENT_CERTIFICATE_REQUIRED."
  }
}

variable "enable_sql_dr_replica" {
  description = "Crea la réplica de lectura de Cloud SQL en dr_region (para promoverla en la conmutación de DR; ver docs/runbooks/conmutacion-dr.md)."
  type        = bool
  default     = true
  nullable    = false
}

# ---------------------------------------------------------------------------
# Memorystore, Storage y Filestore
# ---------------------------------------------------------------------------
variable "memorystore_tier" {
  description = "BASIC o STANDARD_HA."
  type        = string
  default     = "STANDARD_HA"

  validation {
    condition     = contains(["BASIC", "STANDARD_HA"], var.memorystore_tier)
    error_message = "memorystore_tier debe ser BASIC o STANDARD_HA."
  }
}

variable "memorystore_memory_size_gb" {
  description = "Memoria de Memorystore en GB."
  type        = number
  default     = 1
}

variable "storage_name_suffix" {
  description = "Sufijo del bucket: banorte-<entorno>-app-<sufijo>. Los nombres de bucket son globales: cambiarlo si ya está tomado."
  type        = string
  default     = "data"
}

variable "filestore_zone" {
  description = "Zona de Filestore."
  type        = string
  default     = "us-central1-a"
}

variable "filestore_tier" {
  description = "Nivel de Filestore: BASIC_HDD, BASIC_SSD o ZONAL. No se confirmó que BASIC_HDD acepte CMEK: si lo rechaza, usar ZONAL."
  type        = string
  default     = "BASIC_HDD"
}

variable "filestore_capacity_gb" {
  description = "Capacidad de Filestore en GB (mínimo 1024)."
  type        = number
  default     = 1024
}

# ---------------------------------------------------------------------------
# Borde
# ---------------------------------------------------------------------------
variable "ssl_mode" {
  description = "Certificado del balanceador global: self_signed (demo sin dominio, generado con el proveedor tls) o managed (requiere lb_domains reales)."
  type        = string
  default     = "self_signed"

  validation {
    condition     = contains(["self_signed", "managed"], var.ssl_mode)
    error_message = "ssl_mode debe ser self_signed o managed."
  }
}

variable "lb_domains" {
  description = "Nombres DNS del certificado. Con self_signed son el CN y los SAN."
  type        = list(string)
  default     = ["demo.banorte.local"]
  nullable    = false
}

variable "armor_owasp_sensitivity" {
  description = "Sensibilidad de las reglas OWASP de Cloud Armor (0-4)."
  type        = number
  default     = 1
}

variable "armor_preview" {
  description = "Cloud Armor en vista previa: solo registra lo que bloquearía."
  type        = bool
  default     = false
  nullable    = false
}

variable "armor_rate_limit" {
  description = "Límite de peticiones por IP de Cloud Armor (ver modules/cloud-armor)."
  type = object({
    count                      = optional(number, 100)
    interval_sec               = optional(number, 60)
    ban_threshold_count        = optional(number, 300)
    ban_threshold_interval_sec = optional(number, 60)
    ban_duration_sec           = optional(number, 300)
  })
  default  = {}
  nullable = false
}

# ---------------------------------------------------------------------------
# Observabilidad
# ---------------------------------------------------------------------------
variable "enable_observability" {
  description = "Crea las alertas, el uptime check y el dashboard del entorno (modules/observability)."
  type        = bool
  default     = true
  nullable    = false
}

variable "alert_emails" {
  description = "Correos que reciben las alertas del entorno. Vacío = las alertas se crean sin canal; Slack se agrega a mano en la consola."
  type        = list(string)
  default     = []
  nullable    = false
}

# ---------------------------------------------------------------------------
# DR: clúster GKE de respaldo en dr_region y respaldo de las VM
# ---------------------------------------------------------------------------
variable "enable_dr_cluster" {
  description = "Crea el clúster GKE de respaldo en dr_region, con su plan de restauración desde el plan de respaldo del clúster primario. Apagado: se enciende en el simulacro o en la conmutación (ver docs/runbooks/conmutacion-dr.md). Requiere los rangos dr-gke-* de 3-networks/prod."
  type        = bool
  default     = false
  nullable    = false
}

variable "gke_dr_zone" {
  description = "Zona del clúster de respaldo (zonal), dentro de dr_region."
  type        = string
  default     = "us-east4-a"

  validation {
    condition     = can(regex("^us-east4-[a-z]$", var.gke_dr_zone))
    error_message = "gke_dr_zone debe ser una zona de us-east4."
  }
}

variable "gke_dr_master_cidr" {
  description = "/28 del plano de control del clúster de respaldo. Plan de rangos: dev 172.16.0.0/28, qa 172.16.0.16/28, prod 172.16.0.32/28, prod-DR 172.16.0.48/28."
  type        = string
  default     = "172.16.0.48/28"

  validation {
    condition     = can(cidrhost(var.gke_dr_master_cidr, 0)) && endswith(var.gke_dr_master_cidr, "/28") && var.gke_dr_master_cidr != var.gke_master_cidr
    error_message = "gke_dr_master_cidr debe ser un CIDR /28 válido y distinto de gke_master_cidr."
  }
}

variable "gke_dr_node_count" {
  description = "Nodos del clúster de respaldo mientras no recibe la carga (se escala al conmutar)."
  type        = number
  default     = 1

  validation {
    condition     = try(var.gke_dr_node_count >= 1 && floor(var.gke_dr_node_count) == var.gke_dr_node_count, false)
    error_message = "gke_dr_node_count debe ser un entero de al menos 1."
  }
}

variable "enable_vm_backup_plan" {
  description = "Crea el plan diario de Backup and DR para VM (retención vm_backup_retention_days) en la bóveda común de 2-security. Requiere backupdr.backupVaults.associate sobre la bóveda."
  type        = bool
  default     = true
  nullable    = false
}

variable "vm_backup_retention_days" {
  description = "Días que se conserva cada respaldo de VM."
  type        = number
  default     = 30

  validation {
    condition     = try(var.vm_backup_retention_days >= 1 && floor(var.vm_backup_retention_days) == var.vm_backup_retention_days, false)
    error_message = "vm_backup_retention_days debe ser un entero de al menos 1."
  }
}

variable "backup_vm_ids" {
  description = "VM que protege el plan: clave corta => ID de la instancia (projects/<p>/zones/<z>/instances/<vm>). Las VM de la MIG son efímeras (el autoescalador las recrea): solo se listan las que guardan estado."
  type        = map(string)
  default     = {}
  nullable    = false
}

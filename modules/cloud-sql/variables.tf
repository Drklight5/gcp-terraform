variable "project_id" {
  description = "ID del proyecto donde se crea la instancia."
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
  description = "Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>)."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.domain))
    error_message = "domain debe tener 2-21 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "name_suffix" {
  description = "Sufijo del nombre de la instancia (banorte-<entorno>-<dominio>-<name_suffix>)."
  type        = string
  default     = "pg"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,29}[a-z0-9]$", var.name_suffix))
    error_message = "name_suffix debe tener 2-31 caracteres: minúsculas, dígitos o guiones, sin guion al inicio ni al final."
  }
}

variable "region" {
  description = "Región de la instancia primaria: us-central1 o us-east4."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "network_id" {
  description = "ID completo de la VPC con acceso a servicios privados (projects/<p>/global/networks/<n>)."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe ser projects/<proyecto>/global/networks/<nombre>."
  }
}

variable "ssl_mode" {
  description = "TLS de las conexiones. TRUSTED_CLIENT_CERTIFICATE_REQUIRED exige certificado de cliente (lo manejan Cloud SQL Auth Proxy y los conectores); ENCRYPTED_ONLY solo exige TLS."
  type        = string
  default     = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"

  validation {
    condition     = contains(["TRUSTED_CLIENT_CERTIFICATE_REQUIRED", "ENCRYPTED_ONLY"], var.ssl_mode)
    error_message = "ssl_mode debe ser TRUSTED_CLIENT_CERTIFICATE_REQUIRED o ENCRYPTED_ONLY."
  }
}

variable "allocated_ip_range" {
  description = "Nombre del rango de acceso a servicios privados para la IP de la instancia. null usa cualquiera de los rangos de la conexión."
  type        = string
  default     = null

  validation {
    condition     = var.allocated_ip_range == null || can(regex("^[a-z]([-a-z0-9]*[a-z0-9])?$", var.allocated_ip_range))
    error_message = "allocated_ip_range debe ser el nombre de un rango (minúsculas, dígitos o guiones)."
  }
}

variable "kms_key_id" {
  description = "Llave CMEK de la instancia primaria (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la misma región."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }

  validation {
    condition     = try(split("/", var.kms_key_id)[3] == var.region, false)
    error_message = "kms_key_id debe estar en la misma región que la instancia (region)."
  }
}

variable "database_version" {
  description = "Versión de PostgreSQL (POSTGRES_<n>)."
  type        = string
  default     = "POSTGRES_18"

  validation {
    condition     = can(regex("^POSTGRES_[0-9]+$", var.database_version))
    error_message = "database_version debe ser POSTGRES_<n>."
  }
}

variable "sql_tier" {
  description = "Tipo de máquina (edición ENTERPRISE). db-g1-small es shared-core y no tiene SLA; para producción usa db-custom-<cpu>-<memoria>."
  type        = string
  default     = "db-g1-small"

  validation {
    condition     = can(regex("^db-(f1-micro|g1-small|custom-[0-9]+-[0-9]+|n1-(standard|highmem)-[0-9]+)$", var.sql_tier))
    error_message = "sql_tier debe ser db-f1-micro, db-g1-small, db-custom-<cpu>-<mb> o db-n1-*."
  }
}

variable "availability_type" {
  description = "ZONAL (una zona) o REGIONAL (alta disponibilidad con réplica en espera en otra zona)."
  type        = string
  default     = "ZONAL"

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.availability_type)
    error_message = "availability_type debe ser ZONAL o REGIONAL."
  }
}

variable "disk_size_gb" {
  description = "Tamaño inicial del disco SSD en GB (mínimo 10)."
  type        = number
  default     = 10

  validation {
    condition     = var.disk_size_gb >= 10 && floor(var.disk_size_gb) == var.disk_size_gb
    error_message = "disk_size_gb debe ser un entero mayor o igual a 10."
  }
}

variable "disk_autoresize_limit_gb" {
  description = "Tamaño máximo al que crece el disco automáticamente, en GB. 0 no pone límite."
  type        = number
  default     = 50

  validation {
    condition     = var.disk_autoresize_limit_gb == 0 || var.disk_autoresize_limit_gb >= var.disk_size_gb
    error_message = "disk_autoresize_limit_gb debe ser 0 o mayor o igual a disk_size_gb."
  }
}

variable "backup_start_time" {
  description = "Hora de inicio del respaldo diario, en UTC (HH:MM)."
  type        = string
  default     = "07:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_start_time))
    error_message = "backup_start_time debe tener el formato HH:MM."
  }
}

variable "backup_retained_count" {
  description = "Número de respaldos diarios que se conservan (1-365)."
  type        = number
  default     = 7

  validation {
    condition     = var.backup_retained_count >= 1 && var.backup_retained_count <= 365 && floor(var.backup_retained_count) == var.backup_retained_count
    error_message = "backup_retained_count debe ser un entero entre 1 y 365."
  }
}

variable "transaction_log_retention_days" {
  description = "Días de registros de transacciones para point-in-time recovery (1-7 en ENTERPRISE)."
  type        = number
  default     = 7

  validation {
    condition     = var.transaction_log_retention_days >= 1 && var.transaction_log_retention_days <= 7 && floor(var.transaction_log_retention_days) == var.transaction_log_retention_days
    error_message = "transaction_log_retention_days debe ser un entero entre 1 y 7."
  }
}

variable "database_flags" {
  description = "Flags adicionales de PostgreSQL. Las de auditoría y registro que fija el módulo no se pueden cambiar: si se repiten aquí, se ignoran."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "deletion_protection" {
  description = "Protege la instancia (y la réplica) contra borrado, en Terraform y en la API."
  type        = bool
  default     = true
}

variable "enable_dr_replica" {
  description = "Crea una réplica de lectura en dr_region, cifrada con dr_kms_key_id."
  type        = bool
  default     = false
}

variable "dr_region" {
  description = "Región de la réplica DR: us-central1 o us-east4, distinta de region."
  type        = string
  default     = "us-east4"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.dr_region) && var.dr_region != var.region
    error_message = "dr_region debe ser us-central1 o us-east4 y distinta de region."
  }
}

variable "dr_kms_key_id" {
  description = "Llave CMEK de la réplica DR, en dr_region. Obligatoria con enable_dr_replica = true."
  type        = string
  default     = null

  validation {
    condition     = !var.enable_dr_replica || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.dr_kms_key_id))
    error_message = "Con enable_dr_replica = true, dr_kms_key_id debe tener el formato projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>."
  }

  validation {
    condition     = !var.enable_dr_replica || try(split("/", var.dr_kms_key_id)[3] == var.dr_region, false)
    error_message = "dr_kms_key_id debe estar en dr_region."
  }
}

variable "database_name" {
  description = "Nombre de la base de datos de la aplicación."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_]{0,62}$", var.database_name))
    error_message = "database_name debe empezar con letra o guion bajo y tener hasta 63 caracteres: minúsculas, dígitos o guiones bajos."
  }
}

variable "app_user_name" {
  description = "Usuario de PostgreSQL de la aplicación."
  type        = string
  default     = "app"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_]{0,62}$", var.app_user_name)) && !startswith(var.app_user_name, "cloudsql")
    error_message = "app_user_name debe tener hasta 63 caracteres (minúsculas, dígitos o guiones bajos) y no empezar con cloudsql."
  }
}

variable "app_password_secret_id" {
  description = "ID del secreto de Secret Manager con la contraseña del usuario (projects/<p>/secrets/<n>). Debe tener al menos una versión."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/secrets/[^/]+$", var.app_password_secret_id))
    error_message = "app_password_secret_id debe ser projects/<proyecto>/secrets/<nombre>."
  }
}

variable "app_password_version" {
  description = "Versión de la contraseña. Súbela para rotarla: el atributo es de solo escritura y Terraform no detecta el cambio de valor por sí mismo."
  type        = number
  default     = 1

  validation {
    condition     = var.app_password_version >= 1 && floor(var.app_password_version) == var.app_password_version
    error_message = "app_password_version debe ser un entero mayor o igual a 1."
  }
}

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. El módulo agrega env y managed_by = terraform."
  type        = map(string)
  nullable    = false

  validation {
    condition     = alltrue([for k in ["app", "owner", "cost_center"] : contains(keys(var.labels), k)])
    error_message = "labels debe incluir app, owner y cost_center."
  }
}

variable "project_id" {
  description = "ID del proyecto donde se crea el clúster (el de servicio en Shared VPC)."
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
  default     = "app"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,10}$", var.domain))
    error_message = "domain debe tener 2-11 caracteres: minúsculas, dígitos o guiones."
  }
}

variable "region" {
  description = "Región del clúster. Solo us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "regional" {
  description = "true crea un clúster regional (3 zonas); false, zonal en var.zone."
  type        = bool
  default     = false
}

variable "zone" {
  description = "Zona del clúster zonal. Debe pertenecer a var.region."
  type        = string
  default     = "us-central1-a"

  validation {
    condition     = can(regex("^(us-central1|us-east4)-[a-z]$", var.zone))
    error_message = "zone debe tener el formato <región>-<letra> con región us-central1 o us-east4."
  }
}

variable "network_id" {
  description = "ID completo de la VPC: projects/<proyecto>/global/networks/<red>."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/global/networks/[^/]+$", var.network_id))
    error_message = "network_id debe tener el formato projects/<proyecto>/global/networks/<red>."
  }
}

variable "subnetwork_id" {
  description = "ID completo de la subred: projects/<proyecto>/regions/<región>/subnetworks/<subred>."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/regions/[^/]+/subnetworks/[^/]+$", var.subnetwork_id))
    error_message = "subnetwork_id debe tener el formato projects/<proyecto>/regions/<región>/subnetworks/<subred>."
  }
}

variable "pods_range_name" {
  description = "Nombre del rango secundario de la subred para pods."
  type        = string
  default     = "gke-pods"
}

variable "services_range_name" {
  description = "Nombre del rango secundario de la subred para servicios."
  type        = string
  default     = "gke-services"
}

variable "master_ipv4_cidr_block" {
  description = "CIDR /28 (RFC 1918) del plano de control. No debe solaparse con la VPC ni con on-premises."
  type        = string
  default     = "172.16.0.0/28"

  validation {
    condition = (
      can(cidrhost(var.master_ipv4_cidr_block, 0)) &&
      endswith(var.master_ipv4_cidr_block, "/28") &&
      anytrue([
        can(regex("^10\\.", var.master_ipv4_cidr_block)),
        can(regex("^192\\.168\\.", var.master_ipv4_cidr_block)),
        can(regex("^172\\.(1[6-9]|2[0-9]|3[01])\\.", var.master_ipv4_cidr_block)),
      ])
    )
    error_message = "master_ipv4_cidr_block debe ser un CIDR /28 dentro de un rango privado RFC 1918."
  }
}

variable "enable_private_endpoint" {
  description = "true deja el endpoint del plano de control solo con IP privada."
  type        = bool
  default     = true
}

variable "master_authorized_networks" {
  description = "Redes autorizadas a llegar al plano de control (cidr_block y display_name)."
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  default = []

  validation {
    condition     = alltrue([for n in var.master_authorized_networks : can(cidrhost(n.cidr_block, 0))])
    error_message = "Cada cidr_block de master_authorized_networks debe ser un CIDR válido."
  }
}

variable "binary_authorization_mode" {
  description = "Modo de Binary Authorization: PROJECT_SINGLETON_POLICY_ENFORCE o DISABLED."
  type        = string
  default     = "PROJECT_SINGLETON_POLICY_ENFORCE"

  validation {
    condition     = contains(["PROJECT_SINGLETON_POLICY_ENFORCE", "DISABLED"], var.binary_authorization_mode)
    error_message = "binary_authorization_mode debe ser PROJECT_SINGLETON_POLICY_ENFORCE o DISABLED."
  }
}

variable "database_encryption_kms_key_id" {
  description = "ID de la llave KMS (projects/.../cryptoKeys/<llave>) que cifra los secrets de etcd."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.database_encryption_kms_key_id))
    error_message = "database_encryption_kms_key_id debe ser el ID de una llave: projects/<p>/locations/<l>/keyRings/<k>/cryptoKeys/<c>."
  }
}

variable "boot_disk_kms_key_id" {
  description = "ID de la llave KMS (CMEK) del disco de arranque de los nodos."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.boot_disk_kms_key_id))
    error_message = "boot_disk_kms_key_id debe ser el ID de una llave: projects/<p>/locations/<l>/keyRings/<k>/cryptoKeys/<c>."
  }
}

variable "service_account_email" {
  description = "Correo de la cuenta de servicio de los nodos (no se usa la de Compute por defecto)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+@[a-z0-9-]+\\.iam\\.gserviceaccount\\.com$", var.service_account_email))
    error_message = "service_account_email debe ser el correo de una cuenta de servicio."
  }
}

variable "machine_type" {
  description = "Tipo de máquina de los nodos."
  type        = string
  default     = "e2-medium"

  validation {
    condition     = contains(["e2-small", "e2-medium", "e2-standard-2", "e2-standard-4"], var.machine_type)
    error_message = "machine_type debe ser e2-small, e2-medium, e2-standard-2 o e2-standard-4."
  }
}

variable "disk_size_gb" {
  description = "Tamaño del disco de arranque de cada nodo, en GB."
  type        = number
  default     = 30

  validation {
    condition     = var.disk_size_gb >= 20 && var.disk_size_gb <= 500 && floor(var.disk_size_gb) == var.disk_size_gb
    error_message = "disk_size_gb debe ser un entero entre 20 y 500."
  }
}

variable "node_count" {
  description = "Nodos iniciales por zona del node pool."
  type        = number
  default     = 1

  validation {
    condition     = var.node_count >= 1 && floor(var.node_count) == var.node_count
    error_message = "node_count debe ser un entero mayor o igual que 1."
  }
}

variable "min_node_count" {
  description = "Mínimo de nodos por zona del autoescalado."
  type        = number
  default     = 1

  validation {
    condition     = var.min_node_count >= 1 && floor(var.min_node_count) == var.min_node_count
    error_message = "min_node_count debe ser un entero mayor o igual que 1."
  }
}

variable "max_node_count" {
  description = "Máximo de nodos por zona del autoescalado."
  type        = number
  default     = 1

  validation {
    condition     = var.max_node_count >= var.min_node_count && floor(var.max_node_count) == var.max_node_count
    error_message = "max_node_count debe ser un entero mayor o igual que min_node_count."
  }
}

variable "deletion_protection" {
  description = "Protege el clúster contra borrado. false solo en ejemplos y pruebas."
  type        = bool
  default     = true
}

variable "enable_backup_plan" {
  description = "Crea un plan de Backup for GKE (cobra por almacenamiento)."
  type        = bool
  default     = false
}

variable "backup_kms_key_id" {
  description = "ID de la llave KMS que cifra los respaldos. Obligatoria si enable_backup_plan es true."
  type        = string
  default     = null

  validation {
    condition     = var.backup_kms_key_id == null || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", coalesce(var.backup_kms_key_id, "x")))
    error_message = "backup_kms_key_id debe ser el ID de una llave KMS."
  }
}

variable "backup_cron_schedule" {
  description = "Cron (UTC) del respaldo."
  type        = string
  default     = "0 3 * * *"
}

variable "backup_retain_days" {
  description = "Días de retención de cada respaldo."
  type        = number
  default     = 7

  validation {
    condition     = var.backup_retain_days >= 1 && floor(var.backup_retain_days) == var.backup_retain_days
    error_message = "backup_retain_days debe ser un entero mayor o igual que 1."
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

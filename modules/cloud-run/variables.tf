variable "project_id" {
  description = "ID del proyecto donde se crea el servicio (el de servicio en Shared VPC)."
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
  description = "Región del servicio. Solo us-central1 (primaria) o us-east4 (DR)."
  type        = string
  default     = "us-central1"

  validation {
    condition     = contains(["us-central1", "us-east4"], var.region)
    error_message = "region debe ser us-central1 o us-east4."
  }
}

variable "image" {
  description = "Imagen del contenedor (Artifact Registry, por digest o etiqueta)."
  type        = string

  validation {
    condition     = length(var.image) > 0 && !can(regex("\\s", var.image))
    error_message = "image no puede estar vacía ni contener espacios."
  }
}

variable "container_port" {
  description = "Puerto en el que escucha el contenedor."
  type        = number
  default     = 8080

  validation {
    condition     = var.container_port >= 1 && var.container_port <= 65535
    error_message = "container_port debe estar entre 1 y 65535."
  }
}

variable "cpu" {
  description = "Límite de CPU del contenedor."
  type        = string
  default     = "1"

  validation {
    condition     = contains(["1", "2", "4"], var.cpu)
    error_message = "cpu debe ser 1, 2 o 4."
  }
}

variable "memory" {
  description = "Límite de memoria del contenedor."
  type        = string
  default     = "512Mi"

  validation {
    condition     = can(regex("^[0-9]+(Mi|Gi)$", var.memory))
    error_message = "memory debe tener el formato <número>Mi o <número>Gi."
  }
}

variable "env_vars" {
  description = "Variables de entorno en claro (nombre => valor). Los secretos van en secret_env."
  type        = map(string)
  default     = {}
}

variable "secret_env" {
  description = "Variables de entorno tomadas de Secret Manager (nombre => {secret, version})."
  type = map(object({
    secret  = string
    version = optional(string, "latest")
  }))
  default = {}

  validation {
    condition     = alltrue([for v in values(var.secret_env) : can(regex("^projects/[^/]+/secrets/[^/]+$", v.secret)) || can(regex("^[a-zA-Z0-9_-]+$", v.secret))])
    error_message = "Cada secret debe ser un ID de secreto o projects/<proyecto>/secrets/<secreto>."
  }
}

variable "service_account_email" {
  description = "Correo de la cuenta de servicio del servicio (no se usa la de Compute por defecto)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+@[a-z0-9-]+\\.iam\\.gserviceaccount\\.com$", var.service_account_email))
    error_message = "service_account_email debe ser el correo de una cuenta de servicio."
  }
}

variable "kms_key_id" {
  description = "ID de la llave KMS (CMEK) que cifra la imagen del servicio."
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_id))
    error_message = "kms_key_id debe ser el ID de una llave: projects/<p>/locations/<l>/keyRings/<k>/cryptoKeys/<c>."
  }
}

variable "network_id" {
  description = "ID completo de la VPC para Direct VPC egress: projects/<proyecto>/global/networks/<red>."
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

variable "vpc_egress" {
  description = "Tráfico de salida por la VPC: ALL_TRAFFIC o PRIVATE_RANGES_ONLY."
  type        = string
  default     = "ALL_TRAFFIC"

  validation {
    condition     = contains(["ALL_TRAFFIC", "PRIVATE_RANGES_ONLY"], var.vpc_egress)
    error_message = "vpc_egress debe ser ALL_TRAFFIC o PRIVATE_RANGES_ONLY."
  }
}

variable "network_tags" {
  description = "Etiquetas de red de las instancias de Cloud Run, para reglas de firewall."
  type        = list(string)
  default     = []
}

variable "ingress" {
  description = "Ingreso permitido: INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER o INGRESS_TRAFFIC_INTERNAL_ONLY."
  type        = string
  default     = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  validation {
    condition     = contains(["INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER", "INGRESS_TRAFFIC_INTERNAL_ONLY"], var.ingress)
    error_message = "ingress debe ser INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER o INGRESS_TRAFFIC_INTERNAL_ONLY."
  }
}

variable "min_instances" {
  description = "Instancias mínimas (0 permite escalar a cero)."
  type        = number
  default     = 0

  validation {
    condition     = var.min_instances >= 0 && floor(var.min_instances) == var.min_instances
    error_message = "min_instances debe ser un entero mayor o igual que 0."
  }
}

variable "max_instances" {
  description = "Instancias máximas."
  type        = number
  default     = 1

  validation {
    condition     = var.max_instances >= 1 && var.max_instances >= var.min_instances && floor(var.max_instances) == var.max_instances
    error_message = "max_instances debe ser un entero mayor o igual que 1 y que min_instances."
  }
}

variable "deletion_protection" {
  description = "Protege el servicio contra borrado. false solo en ejemplos y pruebas."
  type        = bool
  default     = true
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

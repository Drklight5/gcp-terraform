variable "org_id" {
  type        = string
  description = "ID numérico de la organización; es el padre de las etiquetas de firewall que usa la política de red."
  validation {
    condition     = can(regex("^[0-9]+$", var.org_id))
    error_message = "org_id debe ser numérico."
  }
}

variable "seed_project_id" {
  type        = string
  description = "Proyecto semilla: proyecto de cuota y de facturación de las APIs (user_project_override)."
}

variable "state_bucket" {
  type        = string
  description = "Bucket de estado del proyecto semilla, donde están los estados de 1-org y del hub."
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
  description = "Región de DR (us-east4)."
  default     = "us-east4"
  validation {
    condition     = contains(["us-central1", "us-east4"], var.dr_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "subnet_cidrs" {
  type = object({
    primary          = string
    dr               = optional(string)
    dr_gke_pods      = optional(string)
    dr_gke_services  = optional(string)
    gke_pods         = string
    gke_services     = string
    gke_nodes        = string
    managed_services = string
  })
  description = "Plan IP de prod (10.30.0.0/16): primary es la subred de aplicación, gke_nodes la de los nodos GKE (con los rangos secundarios gke_pods y gke_services), managed_services la reserva de servicios administrados y dr la subred de DR."
  default = {
    primary          = "10.30.0.0/20"
    gke_nodes        = "10.30.16.0/20"
    gke_services     = "10.30.32.0/20"
    gke_pods         = "10.30.64.0/18"
    managed_services = "10.30.240.0/20"
    dr               = "10.30.128.0/20"
    dr_gke_services  = "10.30.160.0/22"
    dr_gke_pods      = "10.30.192.0/20"
  }
}

variable "onprem_cidrs" {
  type        = list(string)
  description = "Rangos del datacenter; ningún CIDR de subnet_cidrs debe solaparse con ellos."
  default     = ["192.168.0.0/16"]
  validation {
    condition     = alltrue([for c in var.onprem_cidrs : can(cidrnetmask(c))])
    error_message = "Cada elemento de onprem_cidrs debe ser un CIDR IPv4 válido."
  }
}

variable "connectivity_mode" {
  type        = string
  description = "Modo de conectividad con el hub: 'ncc' o 'peering'. Debe ser el mismo que el del hub."
  default     = "ncc"
  validation {
    condition     = contains(["ncc", "peering"], var.connectivity_mode)
    error_message = "connectivity_mode debe ser 'ncc' o 'peering'."
  }
}

variable "enable_cloud_ids" {
  type        = bool
  description = "Crea el endpoint de Cloud IDS y el espejo de paquetes de la subred de aplicación. Es costoso: por defecto false."
  default     = false
  nullable    = false
}

variable "enable_test_vm" {
  type        = bool
  description = "Crea una VM de prueba sin IP pública ni cuenta de servicio, con la etiqueta segura admin, para probar el DNS y el ping entrando por IAP. Por defecto false."
  default     = true
  nullable    = false
}

variable "enable_onprem_test" {
  type        = bool
  description = "Crea la prueba de conectividad de prod hacia la VM de onprem-sim (debe ser alcanzable). Actívala cuando onprem-sim y la VPN estén aplicados."
  default     = true
  nullable    = false
}

variable "dev_app_cidr" {
  type        = string
  description = "Subred de aplicación de dev (plan IP): origen de la prueba dev hacia prod, que debe fallar."
  default     = "10.10.0.0/20"
  validation {
    condition     = can(cidrnetmask(var.dev_app_cidr))
    error_message = "dev_app_cidr debe ser un CIDR IPv4 válido."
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

variable "gke_master_cidrs" {
  type        = list(string)
  description = "/28 del plano de control de los clústeres GKE de prod (el primario y el de respaldo en DR); deben coincidir con gke_master_cidr y gke_dr_master_cidr de 5-workloads/prod."
  default     = ["172.16.0.32/28", "172.16.0.48/28"]

  validation {
    condition     = alltrue([for c in var.gke_master_cidrs : can(cidrnetmask(c)) && endswith(c, "/28")])
    error_message = "Cada elemento de gke_master_cidrs debe ser un CIDR /28 válido."
  }
}

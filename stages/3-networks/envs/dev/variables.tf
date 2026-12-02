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
  description = "Entorno de esta raíz. Los workflows lo pasan como TF_VAR_environment; aquí solo se admite dev."
  validation {
    condition     = var.environment == "dev"
    error_message = "Esta raíz es de dev: environment debe ser dev."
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
    gke_pods         = string
    gke_services     = string
    gke_nodes        = string
    managed_services = string
  })
  description = "Plan IP de dev (10.10.0.0/16): primary es la subred de aplicación, gke_nodes la de los nodos GKE (con los rangos secundarios gke_pods y gke_services), managed_services la reserva de servicios administrados y dr la subred de DR (sin DR en este entorno)."
  default = {
    primary          = "10.10.0.0/20"
    gke_nodes        = "10.10.16.0/20"
    gke_services     = "10.10.32.0/20"
    gke_pods         = "10.10.64.0/18"
    managed_services = "10.10.240.0/20"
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

variable "labels" {
  description = "Etiquetas obligatorias: app, owner, cost_center. env se fija a dev y managed_by a terraform."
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

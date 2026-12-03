variable "project_id" {
  type        = string
  description = "ID del proyecto donde vive esta VPC spoke."
}

variable "environment" {
  type        = string
  description = "Entorno: dev, qa o prod."
  validation {
    condition     = contains(["dev", "qa", "prod"], var.environment)
    error_message = "environment debe ser dev, qa o prod."
  }
}

variable "primary_region" {
  type        = string
  description = "Región primaria."
  default     = "us-central1"
  validation {
    condition     = contains(["us-central1", "us-east4"], var.primary_region)
    error_message = "Solo us-central1 o us-east4."
  }
}

variable "dr_region" {
  type        = string
  description = "Región de DR."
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
  description = "CIDRs de la red spoke: primary (subred app), gke_nodes (subred GKE con rangos secundarios gke_pods/gke_services), managed_services (reserva de peering VPC para Cloud SQL/Memorystore), dr (subred DR opcional) y dr_gke_pods/dr_gke_services (rangos secundarios de la subred DR para un clúster GKE de respaldo; ambos o ninguno)."
}

variable "onprem_cidrs" {
  type        = list(string)
  description = "CIDRs on-premises. Ningún CIDR de subnet_cidrs debe solaparse con estos."
  default     = []
}

variable "connectivity_mode" {
  type        = string
  description = "Modo de conectividad con el hub: 'ncc' o 'peering'."
  default     = "ncc"
  validation {
    condition     = contains(["ncc", "peering"], var.connectivity_mode)
    error_message = "connectivity_mode debe ser 'ncc' o 'peering'."
  }
}

variable "hub_network_self_link" {
  type        = string
  description = "Self-link de la VPC hub (requerido para connectivity_mode = 'peering')."
  default     = ""
}

variable "hub_ncc_hub_id" {
  type        = string
  description = "ID del hub NCC (requerido para connectivity_mode = 'ncc')."
  default     = ""
}

variable "enable_shared_vpc_host" {
  type        = bool
  description = "Habilitar este proyecto como host de Shared VPC. Por defecto false: hoy todo vive en un solo proyecto."
  default     = false
}

variable "enable_internet_egress" {
  type        = bool
  description = "Crear ruta 0.0.0.0/0 hacia default-internet-gateway para que Cloud NAT pueda interceptar el tráfico de salida."
  default     = true
}

variable "nat_min_ports_per_vm" {
  type        = number
  description = "Puertos mínimos por VM para Cloud NAT."
  default     = 64
}

variable "labels" {
  type        = map(string)
  description = "Etiquetas adicionales."
  default     = {}
}

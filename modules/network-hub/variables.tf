variable "project_id" {
  type        = string
  description = "ID del proyecto donde vive la VPC hub."
}

variable "environment" {
  type        = string
  description = "Nombre del entorno (siempre 'hub')."
  default     = "hub"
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

variable "hub_cidr_primary" {
  type        = string
  description = "CIDR de la subred hub en la región primaria (ej. 10.0.0.0/24)."
}

variable "hub_cidr_dr" {
  type        = string
  description = "CIDR de la subred hub en la región DR (ej. 10.0.1.0/24)."
}

variable "connectivity_mode" {
  type        = string
  description = "Modo de conectividad entre hub y spokes: 'ncc' o 'peering'."
  default     = "ncc"
  validation {
    condition     = contains(["ncc", "peering"], var.connectivity_mode)
    error_message = "connectivity_mode debe ser 'ncc' o 'peering'."
  }
}

variable "bgp_asn" {
  type        = number
  description = "ASN BGP de los Cloud Routers del hub. Solo ASN privados (64512-65534 o 4200000000-4294967294); debe ser distinto al del datacenter."
  default     = 64514
  validation {
    condition = (
      (var.bgp_asn >= 64512 && var.bgp_asn <= 65534) ||
      (var.bgp_asn >= 4200000000 && var.bgp_asn <= 4294967294)
    )
    error_message = "bgp_asn debe ser un ASN privado (64512-65534 o 4200000000-4294967294)."
  }
}

variable "labels" {
  type        = map(string)
  description = "Etiquetas adicionales a aplicar a todos los recursos."
  default     = {}
}

variable "project_id" {
  type        = string
  description = "ID del proyecto donde se crean las zonas."
}

variable "environment" {
  type        = string
  description = "Nombre del entorno que forma los nombres de las zonas del hub (siempre 'hub')."
  default     = "hub"
}

variable "hub_network_id" {
  type        = string
  description = "ID o self-link de la VPC hub (salida network_id de network-hub). Aloja la zona de reenvío y la de googleapis.com."
}

variable "env_network_ids" {
  type        = map(string)
  description = "ID o self-link de la VPC de cada entorno, por nombre (dev, qa, prod). Puede estar vacío mientras los entornos no existan: solo se crean las zonas del hub."
  default     = {}
  validation {
    condition     = alltrue([for e in keys(var.env_network_ids) : contains(["dev", "qa", "prod"], e)])
    error_message = "env_network_ids solo admite las claves dev, qa o prod."
  }
}

variable "internal_domain" {
  type        = string
  description = "Dominio interno; cada entorno recibe <entorno>.<dominio>."
  default     = "banorte.internal"
  validation {
    condition     = can(regex("^([a-z0-9]([-a-z0-9]*[a-z0-9])?\\.)+[a-z]([-a-z0-9]*[a-z0-9])?$", var.internal_domain))
    error_message = "internal_domain debe ser un nombre de dominio en minúsculas, sin punto final."
  }
}

variable "onprem_domain" {
  type        = string
  description = "Dominio del datacenter que se reenvía al DNS on-premises, sin punto final."
  default     = "corp.local"
  validation {
    condition     = can(regex("^([a-z0-9]([-a-z0-9]*[a-z0-9])?\\.)*[a-z]([-a-z0-9]*[a-z0-9])?$", var.onprem_domain))
    error_message = "onprem_domain debe ser un nombre de dominio en minúsculas, sin punto final."
  }
}

variable "onprem_dns_ip" {
  type        = string
  description = "IP del servidor DNS on-premises al que se reenvía onprem_domain."
  validation {
    condition     = can(cidrhost("${var.onprem_dns_ip}/32", 0))
    error_message = "onprem_dns_ip debe ser una IPv4 válida."
  }
}

variable "restricted_googleapis_ips" {
  type        = list(string)
  description = "IPs de restricted.googleapis.com (rango 199.36.153.4/30)."
  default     = ["199.36.153.4", "199.36.153.5", "199.36.153.6", "199.36.153.7"]
  validation {
    condition     = length(var.restricted_googleapis_ips) > 0 && alltrue([for ip in var.restricted_googleapis_ips : can(regex("^199\\.36\\.153\\.[4-7]$", ip))])
    error_message = "restricted_googleapis_ips solo admite IPs de 199.36.153.4/30."
  }
}

variable "labels" {
  type        = map(string)
  description = "Etiquetas adicionales a aplicar a todas las zonas."
  default     = {}
}

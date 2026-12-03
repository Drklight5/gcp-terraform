variable "project_id" {
  description = "ID del proyecto efímero (único: un ID borrado queda reservado unos 30 días)."
  type        = string
}

variable "folder_id" {
  description = "Carpeta donde se crea el proyecto efímero."
  type        = string
}

variable "billing_account" {
  description = "Cuenta de facturación del proyecto efímero."
  type        = string
}

variable "activate_apis" {
  description = "APIs adicionales que necesita el módulo bajo prueba."
  type        = list(string)
  default     = []
}

variable "enable_sql_agent" {
  description = "Concede a la identidad de servicio de Cloud SQL acceso a la llave."
  type        = bool
  default     = false
}

variable "labels" {
  description = "Etiquetas obligatorias del proyecto."
  type        = map(string)
}

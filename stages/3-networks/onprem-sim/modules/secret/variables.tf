variable "secret_id" {
  type        = string
  description = "ID del secreto de Secret Manager (projects/<proyecto>/secrets/<nombre>)."
  validation {
    condition     = can(regex("^projects/[^/]+/secrets/[^/]+$", var.secret_id))
    error_message = "secret_id debe ser projects/<proyecto>/secrets/<nombre>."
  }
}

terraform {
  required_version = "~> 1.16.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.10"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.10"
    }
    # Espera tras crear el agente de servicio de Secret Manager (secrets.tf).
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }
}

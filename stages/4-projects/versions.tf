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
    # Espera tras crear los agentes de servicio (service_agents.tf).
    time = {
      source  = "hashicorp/time"
      version = "~> 0.13"
    }
  }
}

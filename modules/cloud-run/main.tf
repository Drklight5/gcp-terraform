locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  name = "banorte-${var.environment}-${var.domain}-run"
}

resource "google_cloud_run_v2_service" "this" {
  provider = google-beta

  project             = var.project_id
  name                = local.name
  location            = var.region
  ingress             = var.ingress
  deletion_protection = var.deletion_protection
  labels              = local.labels

  template {
    service_account       = var.service_account_email
    encryption_key        = var.kms_key_id
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2"
    labels                = local.labels

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    vpc_access {
      egress = var.vpc_egress

      network_interfaces {
        network    = var.network_id
        subnetwork = var.subnetwork_id
        tags       = var.network_tags
      }
    }

    containers {
      image = var.image

      ports {
        container_port = var.container_port
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
      }

      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.secret_env
        content {
          name = env.key

          value_source {
            secret_key_ref {
              secret  = env.value.secret
              version = env.value.version
            }
          }
        }
      }
    }
  }
}

# NEG serverless: backend del balanceador de la etapa 5.
resource "google_compute_region_network_endpoint_group" "this" {
  project               = var.project_id
  name                  = "${local.name}-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = google_cloud_run_v2_service.this.name
  }
}

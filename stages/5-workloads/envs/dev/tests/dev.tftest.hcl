# Las lecturas de otras raíces se sustituyen con override_data. mock_provider no admite
# recursos efímeros (Terraform 1.16), ni siquiera dentro de un módulo sustituido: por eso
# google es el proveedor real con un token falso (el plan no llama a la API, como en las
# pruebas de modules/cloud-sql) y module.cloud_sql se sustituye con sus salidas. De los
# módulos solo se ven las salidas: el detalle de cada uno lo cubren sus propias pruebas.
provider "google" {
  project      = "banorte-common-lab-app"
  access_token = "token-falso"
}

mock_provider "google-beta" {}
mock_provider "tls" {}

override_data {
  target = data.terraform_remote_state.projects
  values = {
    outputs = {
      app_project_ids = {
        dev  = "banorte-common-lab-app"
        qa   = "banorte-common-lab-app"
        prod = "banorte-common-lab-app"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.networks
  values = {
    outputs = {
      network_id = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
      subnets = {
        app = {
          id     = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
          name   = "banorte-dev-net-subnet-app"
          region = "us-central1"
          cidr   = "10.10.0.0/20"
        }
        gke = {
          id     = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-gke"
          name   = "banorte-dev-net-subnet-gke"
          region = "us-central1"
          cidr   = "10.10.16.0/20"
        }
      }
      gke_secondary_ranges = {
        pods     = "gke-pods"
        services = "gke-services"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.security
  values = {
    outputs = {
      kms_key_ids = {
        us-central1 = {
          sql       = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-sql"
          storage   = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-storage"
          filestore = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-filestore"
          pd        = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-pd"
          gke       = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-gke"
          secrets   = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-secrets"
          run       = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-run"
          redis     = "projects/banorte-common-lab/locations/us-central1/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-redis"
        }
        us-east4 = {
          sql       = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-sql"
          storage   = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-storage"
          filestore = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-filestore"
          pd        = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-pd"
          gke       = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-gke"
          secrets   = "projects/banorte-common-lab/locations/us-east4/keyRings/banorte-common-sec-kr/cryptoKeys/banorte-common-sec-secrets"
        }
      }
      secret_ids = {
        db-password = "projects/banorte-common-lab/secrets/banorte-common-sec-db-password"
      }
    }
  }
}

override_module {
  target = module.cloud_sql
  outputs = {
    instance_name                 = "banorte-dev-app-pg"
    connection_name               = "banorte-common-lab-app:us-central1:banorte-dev-app-pg"
    private_ip_address            = "10.10.240.3"
    dr_replica_connection_name    = null
    dr_replica_private_ip_address = null
    database_name                 = "app"
    app_user_name                 = "app"
  }
}

variables {
  state_bucket    = "bucket-de-prueba"
  seed_project_id = "banorte-seed-test"
  environment     = "dev"
}

run "defaults_de_dev" {
  command = plan

  assert {
    condition     = length(module.gke) == 0 && length(google_binary_authorization_policy.this) == 0
    error_message = "GKE está apagado por defecto en dev: ni clúster ni política de Binary Authorization."
  }

  assert {
    condition     = length(module.mig) == 1 && length(module.cloud_run) == 1 && length(module.cloud_sql) == 1 && length(module.memorystore) == 1 && length(module.storage) == 1
    error_message = "Dev crea MIG, Cloud Run, Cloud SQL, Memorystore y Storage por defecto."
  }

  assert {
    condition     = length(module.filestore.ip_addresses) == 0
    error_message = "Filestore está apagado por defecto."
  }

  assert {
    condition     = var.deletion_protection == false
    error_message = "En dev deletion_protection es false."
  }

  assert {
    condition     = toset(keys(google_service_account.app)) == toset(["mig", "run"])
    error_message = "Solo se crean las cuentas de servicio de lo que está encendido (mig y run)."
  }
}

run "borde_con_cloud_armor" {
  command = plan

  assert {
    condition     = length(module.cloud_armor) == 1 && length(module.load_balancer) == 1
    error_message = "Dev crea Cloud Armor y el balanceador global por defecto."
  }

  assert {
    condition     = module.cloud_armor[0].name == "banorte-dev-app-armor"
    error_message = "La política de Cloud Armor debe llamarse banorte-dev-app-armor."
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.invoker) == 1
    error_message = "El balanceador necesita roles/run.invoker sobre Cloud Run."
  }
}

run "solo_roles_permitidos_a_las_cuentas" {
  command = plan

  variables {
    enable_gke = true
  }

  assert {
    condition = alltrue([
      for b in google_project_iam_member.app : contains([
        "roles/logging.logWriter",
        "roles/monitoring.metricWriter",
        "roles/monitoring.viewer",
        "roles/stackdriver.resourceMetadata.writer",
        "roles/artifactregistry.reader",
      ], b.role)
    ])
    error_message = "Las cuentas de las apps solo pueden recibir los roles que la condición de 4-projects deja otorgar."
  }
}

run "demo_gke_zonal" {
  command = plan

  variables {
    enable_gke = true
  }

  assert {
    condition     = length(module.gke) == 1 && length(google_binary_authorization_policy.this) == 1
    error_message = "Con enable_gke debe crearse el clúster y la política de Binary Authorization antes."
  }

  assert {
    condition     = google_binary_authorization_policy.this[0].default_admission_rule[0].evaluation_mode == "ALWAYS_DENY" && google_binary_authorization_policy.this[0].global_policy_evaluation_mode == "ENABLE"
    error_message = "La política permite las imágenes de sistema de GKE (ENABLE) y niega el resto por defecto."
  }

  assert {
    condition     = contains([for p in google_binary_authorization_policy.this[0].admission_whitelist_patterns : p.name_pattern], "gke.gcr.io/**")
    error_message = "Debe permitirse gke.gcr.io para que el clúster arranque sus pods."
  }

  assert {
    condition     = toset(keys(google_service_account.app)) == toset(["gke", "mig", "run"])
    error_message = "Con GKE encendido se crea también la cuenta de los nodos."
  }
}

run "filestore_opcional" {
  command = plan

  variables {
    enable_filestore = true
  }

  assert {
    condition     = module.filestore.name != null
    error_message = "Con enable_filestore debe existir la instancia."
  }
}

run "balanceador_interno_opcional" {
  command = plan

  variables {
    enable_internal_lb = true
  }

  assert {
    condition     = length(module.load_balancer) == 1
    error_message = "El balanceador interno se agrega al módulo load-balancer."
  }
}

run "sin_balanceadores" {
  command = plan

  variables {
    enable_external_lb = false
    enable_cloud_armor = true
  }

  assert {
    condition     = length(module.load_balancer) == 0 && length(module.cloud_armor) == 0
    error_message = "Sin balanceador no se crea ni Cloud Armor."
  }
}

run "cloud_run_sin_invocador_publico" {
  command = plan

  variables {
    cloud_run_allow_public_invoker = false
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.invoker) == 0
    error_message = "Con cloud_run_allow_public_invoker = false no se da el invocador a allUsers."
  }
}

run "dos_node_pools_rechazados" {
  command = plan

  variables {
    gke_node_pools = {
      a = {}
      b = {}
    }
  }

  expect_failures = [var.gke_node_pools]
}

run "entorno_incorrecto" {
  command = plan

  variables {
    environment = "prod"
  }

  expect_failures = [var.environment]
}

run "llave_inexistente" {
  command = plan

  variables {
    kms_key_names = { run = "otra" }
  }

  expect_failures = [var.kms_key_names]
}

run "observabilidad_del_entorno" {
  command = plan

  assert {
    condition     = toset(keys(module.observability[0].alert_policy_ids)) == toset(["mig-cpu", "sql-down", "sql-replica-lag", "lb-5xx", "armor-blocks", "lb-uptime"])
    error_message = "Debe haber alertas de CPU, Cloud SQL, 5xx, Cloud Armor y uptime de lo que está encendido."
  }
}

run "sin_observabilidad" {
  command = plan

  variables {
    enable_observability = false
  }

  assert {
    condition     = length(module.observability) == 0
    error_message = "Con enable_observability = false no se crea nada de observabilidad."
  }
}

run "alertas_con_correo" {
  command = plan

  variables {
    alert_emails = ["ops@banorte.example"]
  }

  assert {
    condition     = length(module.observability[0].notification_channel_ids) == 1
    error_message = "Debe haber un canal por correo."
  }
}


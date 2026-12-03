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
      network_id = "projects/banorte-common-lab/global/networks/banorte-prod-net-vpc"
      subnets = {
        app = {
          id     = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-prod-net-subnet-app"
          name   = "banorte-prod-net-subnet-app"
          region = "us-central1"
          cidr   = "10.30.0.0/20"
        }
        gke = {
          id     = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-prod-net-subnet-gke"
          name   = "banorte-prod-net-subnet-gke"
          region = "us-central1"
          cidr   = "10.30.16.0/20"
        }
        dr = {
          id     = "projects/banorte-common-lab/regions/us-east4/subnetworks/banorte-prod-net-subnet-dr"
          name   = "banorte-prod-net-subnet-dr"
          region = "us-east4"
          cidr   = "10.30.128.0/20"
        }
      }
      gke_secondary_ranges = {
        pods     = "gke-pods"
        services = "gke-services"
      }
      dr_gke_secondary_ranges = {
        pods     = "dr-gke-pods"
        services = "dr-gke-services"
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
      backup_vault_id = "projects/banorte-common-lab/locations/us-central1/backupVaults/banorte-common-bkp-vault"
      secret_ids = {
        db-password = "projects/banorte-common-lab/secrets/banorte-common-sec-db-password"
      }
    }
  }
}

override_module {
  target = module.cloud_sql
  outputs = {
    instance_name                 = "banorte-prod-app-pg"
    connection_name               = "banorte-common-lab-app:us-central1:banorte-prod-app-pg"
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
  environment     = "prod"
}

run "defaults_de_prod" {
  command = plan

  assert {
    condition     = length(module.gke) == 1 && length(google_binary_authorization_policy.this) == 1
    error_message = "En prod GKE está encendido por defecto, con su política de Binary Authorization."
  }

  assert {
    condition     = length(module.mig) == 1 && length(module.cloud_run) == 1 && length(module.cloud_sql) == 1 && length(module.memorystore) == 1 && length(module.storage) == 1
    error_message = "Prod crea GKE, MIG, Cloud Run, Cloud SQL, Memorystore y Storage por defecto."
  }

  assert {
    condition     = length(module.filestore.ip_addresses) == 0
    error_message = "Filestore está apagado por defecto."
  }

  assert {
    condition     = var.deletion_protection == true
    error_message = "En prod deletion_protection es true por defecto."
  }

  assert {
    condition     = toset(keys(google_service_account.app)) == toset(["gke", "mig", "run"])
    error_message = "Se crean las cuentas de servicio de GKE, MIG y Cloud Run."
  }
}

run "borde_con_cloud_armor" {
  command = plan

  assert {
    condition     = length(module.cloud_armor) == 1 && length(module.load_balancer) == 1
    error_message = "Dev crea Cloud Armor y el balanceador global por defecto."
  }

  assert {
    condition     = module.cloud_armor[0].name == "banorte-prod-app-armor"
    error_message = "La política de Cloud Armor debe llamarse banorte-prod-app-armor."
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.invoker) == 1
    error_message = "El balanceador necesita roles/run.invoker sobre Cloud Run."
  }
}

run "solo_roles_permitidos_a_las_cuentas" {
  command = plan

  variables {
    enable_mig = true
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
    environment = "dev"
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
run "prod_regional_con_dr" {
  command = plan

  variables {
    enable_sql_dr_replica = true
  }

  assert {
    condition     = var.gke_regional == true && var.sql_availability_type == "REGIONAL" && var.enable_gke_backup_plan == true
    error_message = "Prod: GKE regional, Cloud SQL REGIONAL y plan de Backup for GKE."
  }

  assert {
    condition     = var.gke_master_cidr == "172.16.0.32/28"
    error_message = "Prod: plano de control en 172.16.0.32/28."
  }

  assert {
    condition     = length(module.cloud_sql) == 1
    error_message = "Con la réplica de DR sigue habiendo una sola instancia primaria (la réplica la crea el módulo)."
  }
}

run "observabilidad_del_entorno" {
  command = plan

  assert {
    condition     = toset(keys(module.observability[0].alert_policy_ids)) == toset(["mig-cpu", "gke-cpu", "sql-down", "sql-replica-lag", "lb-5xx", "armor-blocks", "lb-uptime"])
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

run "dr_por_defecto" {
  command = plan

  assert {
    condition     = var.enable_sql_dr_replica == true && var.dr_region == "us-east4"
    error_message = "Prod crea la réplica de Cloud SQL en us-east4 por defecto."
  }

  assert {
    condition     = length(module.gke_dr) == 0 && length(google_gke_backup_restore_plan.dr) == 0
    error_message = "El clúster de respaldo y su plan de restauración están apagados por defecto."
  }

  assert {
    condition     = length(module.gke) == 1 && var.enable_gke_backup_plan == true && var.gke_backup_retain_days == 30
    error_message = "El plan de Backup for GKE del clúster primario es diario con retención de 30 días."
  }

  assert {
    condition     = length(module.vm_backup) == 1 && var.vm_backup_retention_days == 30
    error_message = "El plan de Backup and DR para VM existe por defecto."
  }
}

run "cluster_de_respaldo_en_us_east4" {
  command = plan

  variables {
    enable_dr_cluster = true
  }

  assert {
    condition     = length(module.gke_dr) == 1 && length(google_gke_backup_restore_plan.dr) == 1
    error_message = "Con enable_dr_cluster se crean el clúster de respaldo y su plan de restauración."
  }

  assert {
    condition     = google_gke_backup_restore_plan.dr[0].location == "us-east4" && google_gke_backup_restore_plan.dr[0].name == "banorte-prod-appdr-gke-restore"
    error_message = "El plan de restauración debe estar en us-east4."
  }

  assert {
    condition     = google_gke_backup_restore_plan.dr[0].restore_config[0].volume_data_restore_policy == "RESTORE_VOLUME_DATA_FROM_BACKUP"
    error_message = "La restauración debe incluir los datos de los volúmenes."
  }
}

run "cluster_de_respaldo_sin_gke_primario" {
  command = plan

  variables {
    enable_dr_cluster = true
    enable_gke        = false
  }

  assert {
    condition     = length(module.gke_dr) == 1 && length(google_gke_backup_restore_plan.dr) == 0
    error_message = "Sin clúster primario no hay plan de respaldo del que restaurar."
  }

  assert {
    condition     = length(google_binary_authorization_policy.this) == 1 && length(google_service_account.app) >= 1
    error_message = "El clúster de respaldo necesita su cuenta de servicio y la política de Binary Authorization."
  }
}

run "vm_en_el_plan_de_respaldo" {
  command = plan

  variables {
    backup_vm_ids = { db1 = "projects/banorte-common-lab-app/zones/us-central1-a/instances/banorte-prod-app-db1" }
  }

  assert {
    condition     = length(module.vm_backup[0].association_ids) == 1
    error_message = "La VM debe quedar asociada al plan."
  }
}

run "sin_plan_de_vm" {
  command = plan

  variables {
    enable_vm_backup_plan = false
  }

  assert {
    condition     = length(module.vm_backup) == 0
    error_message = "enable_vm_backup_plan = false no crea el plan."
  }
}

run "rechaza_zona_dr_fuera_de_us_east4" {
  command = plan

  variables {
    gke_dr_zone = "us-central1-a"
  }

  expect_failures = [var.gke_dr_zone]
}

run "rechaza_master_cidr_dr_igual_al_primario" {
  command = plan

  variables {
    gke_dr_master_cidr = "172.16.0.32/28"
  }

  expect_failures = [var.gke_dr_master_cidr]
}

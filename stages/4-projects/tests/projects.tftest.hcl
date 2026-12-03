mock_provider "google" {
  mock_resource "google_project" {
    defaults = {
      number = "111111111111"
    }
  }

  mock_data "google_storage_project_service_account" {
    defaults = {
      email_address = "service-111111111111@gs-project-accounts.iam.gserviceaccount.com"
    }
  }
}
mock_provider "google-beta" {}
mock_provider "time" {}

# El estado remoto de 0-bootstrap y 1-org no existe en las pruebas.
override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      seed_project_id = "terraform-bnt"
      service_accounts = {
        org       = "sa-tf-org@terraform-bnt.iam.gserviceaccount.com"
        security  = "sa-tf-security@terraform-bnt.iam.gserviceaccount.com"
        networks  = "sa-tf-networks@terraform-bnt.iam.gserviceaccount.com"
        projects  = "sa-tf-projects@terraform-bnt.iam.gserviceaccount.com"
        workloads = "sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"
      }
    }
  }
}

# Disposición single de 1-org. shared_vpc_host_project_ids existe en 1-org desde el PR #30.
override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      project_layout = "single"
      folder_ids = {
        common = "folders/111111111111"
        dev    = "folders/222222222222"
        qa     = "folders/333333333333"
        prod   = "folders/444444444444"
      }
      shared_vpc_host_project_ids = {
        dev  = "banorte-common-lab"
        qa   = "banorte-common-lab"
        prod = "banorte-common-lab"
      }
    }
  }
}

variables {
  state_bucket    = "banorte-bootstrap-seed-tfstate"
  billing_account = "0A0A0A-0B0B0B-0C0C0C"
}

run "single_un_solo_proyecto_de_servicio" {
  command = apply

  assert {
    condition     = toset(keys(module.app)) == toset(["common"]) && module.app["common"].project_id == "banorte-common-lab-app"
    error_message = "Con single debe existir solo banorte-common-lab-app."
  }

  assert {
    condition     = local.apps["common"].folder_id == "folders/111111111111"
    error_message = "El proyecto debe estar en la carpeta common."
  }

  assert {
    condition     = local.apps["common"].host == "banorte-common-lab"
    error_message = "El proyecto debe adjuntarse a banorte-common-lab (project-factory crea la adjunción cuando recibe el host)."
  }
}

run "single_apis_y_etiquetas" {
  command = apply

  assert {
    condition = alltrue([
      for api in [
        "container.googleapis.com", "compute.googleapis.com", "run.googleapis.com", "sqladmin.googleapis.com",
        "redis.googleapis.com", "file.googleapis.com", "storage.googleapis.com", "gkebackup.googleapis.com",
        "backupdr.googleapis.com", "artifactregistry.googleapis.com", "binaryauthorization.googleapis.com",
      ] : contains(module.app["common"].enabled_apis, api)
    ])
    error_message = "Faltan APIs de las cargas de la etapa 5."
  }

  assert {
    condition = alltrue([
      for l in ["env", "app", "owner", "cost_center"] : contains(keys(local.app_labels["common"]), l)
    ]) && local.app_labels["common"]["env"] == "common"
    error_message = "Faltan etiquetas obligatorias para el proyecto (el módulo agrega managed_by)."
  }
}

run "single_salidas_para_la_etapa_5" {
  command = apply

  assert {
    condition     = output.app_project_ids == { dev = "banorte-common-lab-app", qa = "banorte-common-lab-app", prod = "banorte-common-lab-app" }
    error_message = "En single, app_project_ids debe repetir el mismo proyecto en dev, qa y prod."
  }

  assert {
    condition     = output.app_project_numbers == { dev = "111111111111", qa = "111111111111", prod = "111111111111" }
    error_message = "app_project_numbers incorrecto."
  }

  assert {
    condition     = output.host_project_ids == { dev = "banorte-common-lab", qa = "banorte-common-lab", prod = "banorte-common-lab" }
    error_message = "host_project_ids debe venir de 1-org."
  }
}

run "single_roles_de_red_sobre_el_host" {
  command = apply

  assert {
    condition = toset([for k, b in google_project_iam_member.host : b.member if b.role == "roles/compute.networkUser"]) == toset([
      "serviceAccount:111111111111@cloudservices.gserviceaccount.com",
      "serviceAccount:service-111111111111@container-engine-robot.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@serverless-robot-prod.iam.gserviceaccount.com",
      "serviceAccount:sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com",
    ])
    error_message = "networkUser: agente de las APIs de Google, GKE, Cloud Run y sa-tf-workloads."
  }

  assert {
    condition     = [for k, b in google_project_iam_member.host : b.member if b.role == "roles/container.hostServiceAgentUser"] == ["serviceAccount:service-111111111111@container-engine-robot.iam.gserviceaccount.com"]
    error_message = "hostServiceAgentUser solo para el agente de GKE."
  }

  assert {
    condition     = alltrue([for k, b in google_project_iam_member.host : b.project == "banorte-common-lab"])
    error_message = "Los permisos de red van sobre el proyecto host."
  }
}

run "single_kms_sobre_el_host_donde_viven_las_llaves" {
  command = apply

  assert {
    condition = toset([for k, b in google_project_iam_member.host : b.member if b.role == "roles/cloudkms.cryptoKeyEncrypterDecrypter"]) == toset([
      "serviceAccount:service-111111111111@container-engine-robot.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@compute-system.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@gcp-sa-cloud-sql.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@gs-project-accounts.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@cloud-filer.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@serverless-robot-prod.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@cloud-redis.iam.gserviceaccount.com",
      "serviceAccount:service-111111111111@gcp-sa-gkebackup.iam.gserviceaccount.com",
    ])
    error_message = "KMS: GKE, Compute, Cloud SQL, Storage, Filestore, Cloud Run, Memorystore y Backup for GKE."
  }
}

run "roles_del_host_dentro_de_la_condicion_de_1_org" {
  command = apply

  assert {
    condition = alltrue([
      for k, b in google_project_iam_member.host : contains([
        "roles/compute.networkUser", "roles/container.hostServiceAgentUser", "roles/cloudkms.cryptoKeyEncrypterDecrypter",
      ], b.role)
    ])
    error_message = "sa-tf-projects solo puede otorgar sobre el host los tres roles de la condición de 1-org."
  }
}

run "agentes_de_servicio_creados" {
  command = apply

  assert {
    condition     = toset(keys(google_project_service_identity.this)) == toset(["common/gke", "common/sql", "common/filestore", "common/run", "common/redis", "common/gkebackup"])
    error_message = "Deben crearse las identidades de GKE, Cloud SQL, Filestore, Cloud Run, Memorystore y Backup for GKE."
  }

  assert {
    condition     = time_sleep.agents.create_duration == "90s"
    error_message = "Debe esperarse a que IAM vea los agentes recién creados."
  }
}

run "roles_minimos_de_sa_tf_workloads" {
  command = apply

  assert {
    condition = toset([for k, b in google_project_iam_member.workloads : b.role]) == toset([
      "roles/container.clusterAdmin",
      "roles/compute.instanceAdmin.v1",
      "roles/compute.loadBalancerAdmin",
      "roles/compute.securityAdmin",
      "roles/run.admin",
      "roles/cloudsql.admin",
      "roles/redis.admin",
      "roles/file.editor",
      "roles/storage.admin",
      "roles/iam.serviceAccountAdmin",
      "roles/iam.serviceAccountUser",
      "roles/gkebackup.admin",
      "roles/backupdr.admin",
      "roles/binaryauthorization.policyEditor",
      "roles/monitoring.editor",
      "roles/logging.configWriter",
    ])
    error_message = "sa-tf-workloads debe tener exactamente los roles mínimos de la etapa 5."
  }

  assert {
    condition     = !contains([for k, b in google_project_iam_member.workloads : b.role], "roles/owner") && !contains([for k, b in google_project_iam_member.workloads : b.role], "roles/editor")
    error_message = "Ni Owner ni Editor."
  }

  assert {
    condition     = alltrue([for k, b in google_project_iam_member.workloads : b.project == "banorte-common-lab-app" && b.member == "serviceAccount:sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"])
    error_message = "Los roles van en el proyecto de servicio y para sa-tf-workloads."
  }
}

run "projectiamadmin_condicionado_para_workloads" {
  command = apply

  assert {
    condition     = google_project_iam_member.workloads_iam_admin["common"].role == "roles/resourcemanager.projectIamAdmin"
    error_message = "sa-tf-workloads necesita projectIamAdmin para dar roles a las cuentas de las apps."
  }

  assert {
    condition = strcontains(google_project_iam_member.workloads_iam_admin["common"].condition[0].expression, "hasOnly(") && alltrue([
      for r in ["roles/logging.logWriter", "roles/monitoring.metricWriter", "roles/monitoring.viewer", "roles/stackdriver.resourceMetadata.writer", "roles/artifactregistry.reader"] :
      strcontains(google_project_iam_member.workloads_iam_admin["common"].condition[0].expression, "'${r}'")
    ])
    error_message = "La condición debe limitar los roles que puede otorgar."
  }
}

run "sin_presupuesto_por_defecto" {
  command = apply

  assert {
    condition     = module.app["common"].budget_id == null
    error_message = "enable_budget = false no debe crear presupuesto."
  }
}

run "con_presupuesto" {
  command = apply

  variables {
    enable_budget = true
    budget_amount = 5000
  }

  assert {
    condition     = module.app["common"].budget_id != null
    error_message = "enable_budget = true debe crear el presupuesto."
  }
}

run "sufijo_del_id_de_proyecto" {
  command = apply

  variables {
    project_id_suffix = "a1b2"
  }

  assert {
    condition     = module.app["common"].project_id == "banorte-common-lab-app-a1b2"
    error_message = "El sufijo debe agregarse al ID."
  }
}

run "full_un_proyecto_por_entorno" {
  command = apply

  override_data {
    target = data.terraform_remote_state.org
    values = {
      outputs = {
        project_layout = "full"
        folder_ids = {
          common = "folders/111111111111"
          dev    = "folders/222222222222"
          qa     = "folders/333333333333"
          prod   = "folders/444444444444"
        }
        shared_vpc_host_project_ids = {
          dev  = "banorte-dev-net-spoke"
          qa   = "banorte-qa-net-spoke"
          prod = "banorte-prod-net-spoke"
        }
      }
    }
  }

  assert {
    condition     = output.app_project_ids == { dev = "banorte-dev-app-core", qa = "banorte-qa-app-core", prod = "banorte-prod-app-core" }
    error_message = "En full debe haber un proyecto banorte-<env>-app-core por entorno."
  }

  assert {
    condition = alltrue([
      for e, f in { dev = "222222222222", qa = "333333333333", prod = "444444444444" } :
      local.apps[e].folder_id == "folders/${f}" && local.app_labels[e]["env"] == e
    ])
    error_message = "Cada proyecto debe estar en la carpeta de su entorno y con su etiqueta env."
  }

  assert {
    condition     = alltrue([for e in ["dev", "qa", "prod"] : local.apps[e].host == "banorte-${e}-net-spoke"])
    error_message = "Cada proyecto debe adjuntarse al host de su entorno."
  }

  assert {
    condition     = output.host_project_ids == { dev = "banorte-dev-net-spoke", qa = "banorte-qa-net-spoke", prod = "banorte-prod-net-spoke" }
    error_message = "host_project_ids incorrecto."
  }
}

run "full_sin_kms_sobre_el_host_y_con_salida_de_agentes" {
  command = apply

  override_data {
    target = data.terraform_remote_state.org
    values = {
      outputs = {
        project_layout = "full"
        folder_ids = {
          common = "folders/111111111111"
          dev    = "folders/222222222222"
          qa     = "folders/333333333333"
          prod   = "folders/444444444444"
        }
        shared_vpc_host_project_ids = {
          dev  = "banorte-dev-net-spoke"
          qa   = "banorte-qa-net-spoke"
          prod = "banorte-prod-net-spoke"
        }
      }
    }
  }

  assert {
    condition     = length([for k, b in google_project_iam_member.host : b.role if b.role == "roles/cloudkms.cryptoKeyEncrypterDecrypter"]) == 0
    error_message = "En full las llaves no están en el host: no se da KMS sobre él."
  }

  assert {
    condition     = length([for k, b in google_project_iam_member.host : b.role if b.role == "roles/compute.networkUser"]) == 12 && length([for k, b in google_project_iam_member.host : b.role if b.role == "roles/container.hostServiceAgentUser"]) == 3
    error_message = "Cada entorno recibe networkUser (4 agentes) y hostServiceAgentUser (1) sobre su host."
  }

  assert {
    condition     = toset(keys(output.kms_service_agents)) == toset(["dev", "qa", "prod"]) && toset(keys(output.kms_service_agents["prod"])) == toset(["gke", "compute", "sql", "storage", "filestore", "run", "redis", "gkebackup"])
    error_message = "kms_service_agents debe listar los ocho agentes por entorno."
  }

  assert {
    condition     = length(google_project_iam_member.workloads) == 3 * 16 && length(google_project_service_identity.this) == 18
    error_message = "En full, los roles de sa-tf-workloads y las identidades se crean en cada proyecto."
  }
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone" }
  }

  expect_failures = [var.labels]
}

run "rechaza_region_invalida" {
  command = plan

  variables {
    primary_region = "europe-west1"
  }

  expect_failures = [var.primary_region]
}

run "rechaza_billing_invalido" {
  command = plan

  variables {
    billing_account = "123"
  }

  expect_failures = [var.billing_account]
}

run "rechaza_sufijo_invalido" {
  command = plan

  variables {
    project_id_suffix = "A1-B2"
  }

  expect_failures = [var.project_id_suffix]
}

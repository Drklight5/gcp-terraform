mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-dev-bkp-prj"
  environment = "dev"
  domain      = "bkp"
  labels = {
    env         = "dev"
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "boveda_con_valores_por_defecto" {
  command = plan

  assert {
    condition     = google_backup_dr_backup_vault.this[0].backup_vault_id == "banorte-dev-bkp-vault"
    error_message = "La bóveda no sigue la convención de nombres."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].location == "us-central1" && google_backup_dr_backup_vault.this[0].project == "banorte-dev-bkp-prj"
    error_message = "Región o proyecto incorrectos."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].backup_minimum_enforced_retention_duration == "604800s"
    error_message = "La retención mínima por defecto debe ser de 7 días (604800s)."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].access_restriction == "WITHIN_ORGANIZATION"
    error_message = "El acceso por defecto debe limitarse a la organización."
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].deletion_policy == "PREVENT"
    error_message = "Terraform no debe poder destruir la bóveda por defecto."
  }

  assert {
    condition     = length(google_backup_dr_backup_vault.this[0].encryption_config) == 0
    error_message = "Sin kms_key_id no debe configurarse CMEK."
  }
}

run "retencion_configurable" {
  command = plan

  variables {
    minimum_retention_days = 30
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].backup_minimum_enforced_retention_duration == "2592000s"
    error_message = "30 días deben convertirse a 2592000s."
  }
}

run "etiquetas_obligatorias" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      contains(keys(google_backup_dr_backup_vault.this[0].labels), k)
    ]) && google_backup_dr_backup_vault.this[0].labels["managed_by"] == "terraform"
    error_message = "Faltan etiquetas obligatorias."
  }
}

run "cmek_y_region_de_dr" {
  command = plan

  variables {
    location   = "us-east4"
    kms_key_id = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-backup"
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].encryption_config[0].kms_key_name == var.kms_key_id && google_backup_dr_backup_vault.this[0].location == "us-east4"
    error_message = "La bóveda debe usar la llave CMEK y la región de DR."
  }
}

run "opciones_para_pruebas" {
  command = plan

  variables {
    deletion_policy    = "DELETE"
    access_restriction = "WITHIN_PROJECT"
    force_update       = true
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].deletion_policy == "DELETE" && google_backup_dr_backup_vault.this[0].access_restriction == "WITHIN_PROJECT" && google_backup_dr_backup_vault.this[0].force_update == true
    error_message = "deletion_policy, access_restriction y force_update deben aplicarse."
  }
}

run "entorno_common" {
  command = plan

  variables {
    environment = "common"
  }

  assert {
    condition     = google_backup_dr_backup_vault.this[0].backup_vault_id == "banorte-common-bkp-vault"
    error_message = "El entorno common debe componer banorte-common-<dominio>-vault."
  }
}

run "rechaza_retencion_cero" {
  command = plan

  variables {
    minimum_retention_days = 0
  }

  expect_failures = [var.minimum_retention_days]
}

run "rechaza_retencion_fraccionaria" {
  command = plan

  variables {
    minimum_retention_days = 1.5
  }

  expect_failures = [var.minimum_retention_days]
}

run "rechaza_region_no_permitida" {
  command = plan

  variables {
    location = "us-west1"
  }

  expect_failures = [var.location]
}

run "rechaza_acceso_invalido" {
  command = plan

  variables {
    access_restriction = "PUBLICO"
  }

  expect_failures = [var.access_restriction]
}

run "rechaza_kms_invalida" {
  command = plan

  variables {
    kms_key_id = "mi-llave"
  }

  expect_failures = [var.kms_key_id]
}

run "rechaza_politica_de_borrado_invalida" {
  command = plan

  variables {
    deletion_policy = "FORCE"
  }

  expect_failures = [var.deletion_policy]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { env = "dev" }
  }

  expect_failures = [var.labels]
}

run "plan_diario_de_30_dias_con_asociacion" {
  command = plan

  variables {
    create_backup_plan     = true
    minimum_retention_days = 7
    associations = {
      vm1 = "projects/banorte-dev-bkp-prj/zones/us-central1-a/instances/banorte-dev-app-vm1"
    }
  }

  assert {
    condition     = google_backup_dr_backup_plan.this[0].backup_plan_id == "banorte-dev-bkp-vm-diario" && google_backup_dr_backup_plan.this[0].resource_type == "compute.googleapis.com/Instance"
    error_message = "El plan debe llamarse banorte-<entorno>-<dominio>-vm-diario y proteger instancias."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this[0].backup_rules[0].backup_retention_days == 30 && google_backup_dr_backup_plan.this[0].backup_rules[0].standard_schedule[0].recurrence_type == "DAILY"
    error_message = "El plan debe ser diario con retención de 30 días."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this[0].project == "banorte-dev-bkp-prj" && google_backup_dr_backup_plan_association.this["vm1"].project == "banorte-dev-bkp-prj"
    error_message = "Con la bóveda del módulo, plan y asociación van en project_id."
  }

  assert {
    condition     = google_backup_dr_backup_plan_association.this["vm1"].backup_plan_association_id == "banorte-dev-bkp-vm-diario-vm1" && google_backup_dr_backup_plan_association.this["vm1"].location == "us-central1"
    error_message = "La asociación debe nombrarse con la clave y estar en la región del plan."
  }
}

run "sin_plan_no_hay_asociaciones" {
  command = plan

  variables {
    associations = { vm1 = "projects/p/zones/us-central1-a/instances/vm1" }
  }

  assert {
    condition     = length(google_backup_dr_backup_plan.this) == 0 && length(google_backup_dr_backup_plan_association.this) == 0
    error_message = "Sin create_backup_plan no se crean plan ni asociaciones."
  }
}

run "plan_en_boveda_existente" {
  command = plan

  variables {
    create_vault       = false
    create_backup_plan = true
    existing_vault_id  = "projects/banorte-common-lab/locations/us-central1/backupVaults/banorte-common-bkp-vault"
  }

  assert {
    condition     = length(google_backup_dr_backup_vault.this) == 0 && google_backup_dr_backup_plan.this[0].backup_vault == var.existing_vault_id
    error_message = "Con create_vault = false el plan debe usar la bóveda existente."
  }

  assert {
    condition     = google_backup_dr_backup_plan.this[0].project == "banorte-common-lab" && output.backup_plan_project_id == "banorte-common-lab"
    error_message = "El plan debe crearse en el proyecto de la bóveda, no en el del recurso."
  }
}

run "rechaza_plan_sin_boveda" {
  command = plan

  variables {
    create_vault       = false
    create_backup_plan = true
  }

  expect_failures = [google_backup_dr_backup_plan.this]
}

run "rechaza_retencion_menor_que_la_boveda" {
  command = plan

  variables {
    create_backup_plan     = true
    minimum_retention_days = 14
    backup_retention_days  = 7
  }

  expect_failures = [google_backup_dr_backup_plan.this]
}

run "rechaza_ventana_fuera_de_dia" {
  command = plan

  variables {
    backup_start_hour   = 22
    backup_window_hours = 6
  }

  expect_failures = [var.backup_window_hours]
}

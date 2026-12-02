# mock_provider no admite recursos efímeros (Terraform 1.16), así que el módulo que
# lee el secreto se sustituye con override_module. Con eso el proveedor google no
# abre ningún secreto y basta un token falso: el plan no llama a la API.
provider "google" {
  project      = "banorte-dev-data-prj"
  access_token = "token-falso"
}
mock_provider "google-beta" {}

override_module {
  target = module.secret
  outputs = {
    secret_data = "secreto-de-prueba"
  }
}

variables {
  project_id             = "banorte-dev-data-prj"
  environment            = "dev"
  domain                 = "data"
  network_id             = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  kms_key_id             = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-sql"
  app_password_secret_id = "projects/banorte-dev-sec-kms/secrets/banorte-dev-sec-sql-app-password"
  deletion_protection    = false
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "sin_ip_publica" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].ipv4_enabled == false
    error_message = "La instancia no debe tener IP pública."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].private_network == var.network_id
    error_message = "La instancia debe usar la red privada recibida."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].ip_configuration[0].ssl_mode == "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    error_message = "Las conexiones deben exigir TLS con certificado de cliente."
  }
}

run "respaldos_pitr_y_cmek" {
  command = plan

  assert {
    condition     = google_sql_database_instance.primary.settings[0].backup_configuration[0].enabled && google_sql_database_instance.primary.settings[0].backup_configuration[0].point_in_time_recovery_enabled
    error_message = "Deben estar activos los respaldos diarios y point-in-time recovery."
  }

  assert {
    condition     = google_sql_database_instance.primary.encryption_key_name == var.kms_key_id
    error_message = "La instancia debe usar la llave CMEK."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].availability_type == "ZONAL" && google_sql_database_instance.primary.settings[0].tier == "db-g1-small"
    error_message = "Los valores por defecto deben ser zonales y pequeños."
  }

  assert {
    condition     = google_sql_database_instance.primary.deletion_protection == false && google_sql_database_instance.primary.settings[0].deletion_protection_enabled == false
    error_message = "deletion_protection debe seguir la variable."
  }

  assert {
    condition     = length([for f in google_sql_database_instance.primary.settings[0].database_flags : f if f.name == "cloudsql.enable_pgaudit" && f.value == "on"]) == 1
    error_message = "pgaudit debe estar activo."
  }

  assert {
    condition     = google_sql_database_instance.primary.database_version == "POSTGRES_18"
    error_message = "La versión por defecto debe ser la mayor más reciente."
  }

  assert {
    condition     = length(google_sql_database_instance.dr_replica) == 0
    error_message = "Sin enable_dr_replica no debe crearse la réplica."
  }
}

run "regional" {
  command = plan

  variables {
    availability_type = "REGIONAL"
    database_flags = {
      "max_connections" = "50"
      "log_statement"   = "none"
    }
  }

  assert {
    condition     = length([for f in google_sql_database_instance.primary.settings[0].database_flags : f if f.name == "max_connections" && f.value == "50"]) == 1
    error_message = "Deben agregarse las flags adicionales."
  }

  assert {
    condition     = [for f in google_sql_database_instance.primary.settings[0].database_flags : f.value if f.name == "log_statement"] == ["ddl"]
    error_message = "Las flags de seguridad del módulo no deben poder sobrescribirse."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].availability_type == "REGIONAL"
    error_message = "availability_type debe seguir la variable."
  }
}

# El valor del secreto llega solo por password_wo: no aparece en password, en el
# plan ni en las salidas.
run "contrasena_solo_escritura" {
  command = plan

  assert {
    condition     = google_sql_user.app.password == null
    error_message = "No debe usarse password: el valor quedaría en el estado."
  }

  assert {
    condition     = google_sql_user.app.password_wo == null
    error_message = "password_wo es de solo escritura: el plan no debe mostrar su valor."
  }

  assert {
    condition     = tostring(google_sql_user.app.password_wo_version) == "1"
    error_message = "El usuario debe recibir la versión del secreto en password_wo_version."
  }

  assert {
    condition     = google_sql_user.app.name == "app" && google_sql_database.app.name == "app"
    error_message = "Usuario o base de datos incorrectos."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_sql_database_instance.primary.settings[0].user_labels[k], "") != ""])
    error_message = "La instancia debe llevar las cinco etiquetas."
  }

  assert {
    condition     = google_sql_database_instance.primary.settings[0].user_labels["managed_by"] == "terraform" && google_sql_database_instance.primary.settings[0].user_labels["env"] == "dev"
    error_message = "managed_by debe ser terraform y env debe coincidir con environment."
  }

  assert {
    condition     = google_sql_database_instance.primary.name == "banorte-dev-data-pg"
    error_message = "La instancia no sigue la convención de nombres."
  }
}

run "replica_dr" {
  command = plan

  variables {
    enable_dr_replica = true
    dr_kms_key_id     = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/banorte-dev-sec-kr-dr/cryptoKeys/banorte-dev-sec-sql"
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].region == "us-east4" && google_sql_database_instance.dr_replica[0].encryption_key_name == var.dr_kms_key_id
    error_message = "La réplica debe estar en dr_region con su propia llave."
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].settings[0].ip_configuration[0].ipv4_enabled == false
    error_message = "La réplica no debe tener IP pública."
  }

  assert {
    condition     = google_sql_database_instance.dr_replica[0].settings[0].user_labels["managed_by"] == "terraform"
    error_message = "La réplica debe llevar las etiquetas."
  }
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone" }
  }

  expect_failures = [var.labels]
}

run "rechaza_llave_de_otra_region" {
  command = plan

  variables {
    kms_key_id = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/kr/cryptoKeys/k"
  }

  expect_failures = [var.kms_key_id]
}

run "rechaza_dr_sin_llave" {
  command = plan

  variables {
    enable_dr_replica = true
  }

  expect_failures = [var.dr_kms_key_id]
}

run "rechaza_availability_type" {
  command = plan

  variables {
    availability_type = "MULTI_REGION"
  }

  expect_failures = [var.availability_type]
}

run "rechaza_red_sin_id_completo" {
  command = plan

  variables {
    network_id = "banorte-dev-net-vpc"
  }

  expect_failures = [var.network_id]
}

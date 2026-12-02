mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-dev-sec-prj"
  environment = "dev"
  domain      = "sec"
  kms_key_ids = {
    "us-central1" = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr-uc1/cryptoKeys/banorte-dev-sec-secrets"
    "us-east4"    = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/banorte-dev-sec-kr-ue4/cryptoKeys/banorte-dev-sec-secrets"
  }
  secrets = {
    "db-password" = {
      iam_members = [
        { role = "roles/secretmanager.secretAccessor", member = "serviceAccount:app@banorte-dev-sec-prj.iam.gserviceaccount.com" },
        { role = "roles/secretmanager.secretVersionAdder", member = "group:grp-security-admins@example.com" },
      ]
    }
    "api-token" = {}
  }
  labels = {
    env         = "dev"
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "replicacion_en_dos_regiones_con_cmek" {
  command = plan

  assert {
    condition     = toset([for r in google_secret_manager_secret.this["db-password"].replication[0].user_managed[0].replicas : r.location]) == toset(["us-central1", "us-east4"])
    error_message = "Las réplicas deben estar en us-central1 y us-east4."
  }

  assert {
    condition = alltrue([
      for r in google_secret_manager_secret.this["db-password"].replication[0].user_managed[0].replicas :
      r.customer_managed_encryption[0].kms_key_name == var.kms_key_ids[r.location]
    ])
    error_message = "Cada réplica debe usar la llave CMEK de su región."
  }

  assert {
    condition     = length(google_secret_manager_secret.this["db-password"].replication[0].auto) == 0
    error_message = "No debe usarse replicación automática."
  }
}

run "nombres_etiquetas_y_proteccion" {
  command = plan

  assert {
    condition     = google_secret_manager_secret.this["db-password"].secret_id == "banorte-dev-sec-db-password" && google_secret_manager_secret.this["api-token"].secret_id == "banorte-dev-sec-api-token"
    error_message = "Los secretos no siguen la convención de nombres."
  }

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      contains(keys(google_secret_manager_secret.this["api-token"].labels), k)
    ]) && google_secret_manager_secret.this["api-token"].labels["managed_by"] == "terraform"
    error_message = "Faltan etiquetas obligatorias."
  }

  assert {
    condition     = google_secret_manager_secret.this["api-token"].deletion_protection == true
    error_message = "La protección contra borrado debe estar activa por defecto."
  }
}

run "solo_contenedores_sin_versiones" {
  command = plan

  assert {
    condition     = length(google_secret_manager_secret.this) == 2
    error_message = "Debe crearse un contenedor por secreto."
  }
}

run "permisos_por_secreto" {
  command = plan

  assert {
    condition     = length(google_secret_manager_secret_iam_member.this) == 2
    error_message = "Se esperan dos permisos (solo db-password los declara)."
  }

  assert {
    condition     = google_secret_manager_secret_iam_member.this["db-password/roles/secretmanager.secretAccessor/serviceAccount:app@banorte-dev-sec-prj.iam.gserviceaccount.com"].role == "roles/secretmanager.secretAccessor"
    error_message = "El permiso de lectura debe otorgarse a la cuenta de servicio."
  }

  assert {
    condition     = alltrue([for k, b in google_secret_manager_secret_iam_member.this : startswith(k, "db-password/")])
    error_message = "api-token no declara permisos."
  }
}

run "sin_proteccion_para_pruebas" {
  command = plan

  variables {
    deletion_protection = false
  }

  assert {
    condition     = google_secret_manager_secret.this["api-token"].deletion_protection == false
    error_message = "deletion_protection = false debe aplicarse."
  }
}

run "rechaza_llaves_incompletas" {
  command = plan

  variables {
    kms_key_ids = {
      "us-central1" = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/kr/cryptoKeys/k"
    }
  }

  expect_failures = [var.kms_key_ids]
}

run "rechaza_llave_de_otra_region" {
  command = plan

  variables {
    kms_key_ids = {
      "us-central1" = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/kr/cryptoKeys/k"
      "us-east4"    = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/kr/cryptoKeys/k"
    }
  }

  expect_failures = [var.kms_key_ids]
}

run "rechaza_rol_de_administracion" {
  command = plan

  variables {
    secrets = {
      "db-password" = {
        iam_members = [{ role = "roles/secretmanager.admin", member = "group:grp-security-admins@example.com" }]
      }
    }
  }

  expect_failures = [var.secrets]
}

run "rechaza_miembro_sin_prefijo" {
  command = plan

  variables {
    secrets = {
      "db-password" = {
        iam_members = [{ role = "roles/secretmanager.secretAccessor", member = "app@banorte-dev-sec-prj.iam.gserviceaccount.com" }]
      }
    }
  }

  expect_failures = [var.secrets]
}

run "rechaza_sin_secretos" {
  command = plan

  variables {
    secrets = {}
  }

  expect_failures = [var.secrets]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { env = "dev" }
  }

  expect_failures = [var.labels]
}

run "entorno_common" {
  command = plan

  variables {
    environment = "common"
  }

  assert {
    condition     = google_secret_manager_secret.this["api-token"].secret_id == "banorte-common-sec-api-token"
    error_message = "El entorno common debe componer banorte-common-<dominio>-..."
  }
}

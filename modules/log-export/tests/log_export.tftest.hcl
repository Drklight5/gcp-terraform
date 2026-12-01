mock_provider "google" {
  mock_resource "google_logging_organization_sink" {
    defaults = {
      writer_identity = "serviceAccount:service-org-123456789012@gcp-sa-logging.iam.gserviceaccount.com"
    }
  }
}
mock_provider "google-beta" {}

variables {
  org_id             = "123456789012"
  logging_project_id = "banorte-dev-log-prj"
  environment        = "dev"
  domain             = "log"
}

run "sink_de_organizacion_con_logs_de_auditoria" {
  command = plan

  assert {
    condition     = google_logging_organization_sink.this.include_children == true
    error_message = "El sink debe incluir los recursos hijos."
  }

  assert {
    condition     = google_logging_organization_sink.this.org_id == var.org_id
    error_message = "El sink debe crearse en la organización."
  }

  assert {
    condition     = google_logging_organization_sink.this.filter == "logName:\"cloudaudit.googleapis.com\""
    error_message = "El filtro por defecto debe seleccionar los logs de auditoría."
  }

  assert {
    condition     = google_logging_organization_sink.this.name == "banorte-dev-log-audit-sink"
    error_message = "El sink no sigue la convención de nombres."
  }

  assert {
    condition     = google_logging_organization_sink.this.destination == "logging.googleapis.com/projects/banorte-dev-log-prj/locations/us-central1/buckets/banorte-dev-log-audit-logs"
    error_message = "El destino debe ser el bucket de logs del proyecto de logging."
  }
}

run "bucket_con_valores_por_defecto" {
  command = plan

  assert {
    condition     = google_logging_project_bucket_config.this.project == "banorte-dev-log-prj"
    error_message = "El bucket debe crearse en el proyecto de logging."
  }

  assert {
    condition     = google_logging_project_bucket_config.this.bucket_id == "banorte-dev-log-audit-logs"
    error_message = "El bucket no sigue la convención de nombres."
  }

  assert {
    condition     = google_logging_project_bucket_config.this.retention_days == 365
    error_message = "La retención por defecto debe ser de 365 días."
  }

  assert {
    condition     = google_logging_project_bucket_config.this.locked == false
    error_message = "El bucket no debe bloquearse por defecto."
  }

  assert {
    condition     = length(google_logging_project_bucket_config.this.cmek_settings) == 0
    error_message = "Sin kms_key_id no debe configurarse CMEK."
  }
}

run "retencion_bloqueo_y_cmek_configurables" {
  command = plan

  variables {
    retention_days = 400
    locked         = true
    location       = "us-east4"
    kms_key_id     = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-logging"
  }

  assert {
    condition     = google_logging_project_bucket_config.this.retention_days == 400
    error_message = "retention_days debe aplicarse al bucket."
  }

  assert {
    condition     = google_logging_project_bucket_config.this.locked == true
    error_message = "locked debe aplicarse al bucket."
  }

  assert {
    condition     = google_logging_project_bucket_config.this.cmek_settings[0].kms_key_name == var.kms_key_id
    error_message = "El bucket debe usar la llave CMEK."
  }

  assert {
    condition     = endswith(google_logging_organization_sink.this.destination, "/locations/us-east4/buckets/banorte-dev-log-audit-logs")
    error_message = "El destino debe seguir la región del bucket."
  }
}

run "permiso_de_la_identidad_del_sink" {
  command = apply

  assert {
    condition     = google_project_iam_member.sink_writer.role == "roles/logging.bucketWriter"
    error_message = "La identidad del sink solo requiere roles/logging.bucketWriter."
  }

  assert {
    condition     = google_project_iam_member.sink_writer.project == "banorte-dev-log-prj"
    error_message = "El permiso debe otorgarse en el proyecto de logging."
  }

  assert {
    condition     = google_project_iam_member.sink_writer.member == google_logging_organization_sink.this.writer_identity
    error_message = "El permiso debe otorgarse a la identidad del sink."
  }

  assert {
    condition     = google_project_iam_member.sink_writer.condition[0].expression == "resource.name.endsWith(\"locations/us-central1/buckets/banorte-dev-log-audit-logs\")"
    error_message = "El permiso debe limitarse al bucket de auditoría."
  }

  assert {
    condition     = output.writer_identity == "serviceAccount:service-org-123456789012@gcp-sa-logging.iam.gserviceaccount.com"
    error_message = "writer_identity debe exponerse como salida."
  }

  assert {
    condition     = output.bucket_name == "projects/banorte-dev-log-prj/locations/us-central1/buckets/banorte-dev-log-audit-logs"
    error_message = "bucket_name debe ser la ruta completa del bucket."
  }
}

run "rechaza_org_id_con_prefijo" {
  command = plan

  variables {
    org_id = "organizations/123456789012"
  }

  expect_failures = [var.org_id]
}

run "rechaza_region_no_permitida" {
  command = plan

  variables {
    location = "global"
  }

  expect_failures = [var.location]
}

run "rechaza_retencion_fuera_de_rango" {
  command = plan

  variables {
    retention_days = 3651
  }

  expect_failures = [var.retention_days]
}

run "rechaza_retencion_cero" {
  command = plan

  variables {
    retention_days = 0
  }

  expect_failures = [var.retention_days]
}

run "rechaza_filtro_vacio" {
  command = plan

  variables {
    filter = "  "
  }

  expect_failures = [var.filter]
}

run "rechaza_kms_invalida" {
  command = plan

  variables {
    kms_key_id = "mi-llave"
  }

  expect_failures = [var.kms_key_id]
}

run "entorno_common" {
  command = plan

  variables {
    environment = "common"
  }

  assert {
    condition     = google_logging_organization_sink.this.name == "banorte-common-log-audit-sink" && google_logging_project_bucket_config.this.bucket_id == "banorte-common-log-audit-logs"
    error_message = "El entorno common debe componer los nombres banorte-common-<dominio>-..."
  }
}

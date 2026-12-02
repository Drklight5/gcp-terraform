mock_provider "google" {
  mock_resource "google_cloud_ids_endpoint" {
    defaults = {
      id                       = "projects/banorte-test-project/locations/us-central1-a/endpoints/banorte-prod-net-ids"
      endpoint_forwarding_rule = "https://www.googleapis.com/compute/v1/projects/banorte-test-project/regions/us-central1/forwardingRules/ids-fr"
    }
  }
}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-test-project"
  environment = "prod"
  network_id  = "projects/banorte-test-project/global/networks/banorte-prod-net-vpc"
}

run "no_se_crea_por_defecto" {
  command = plan

  assert {
    condition     = length(google_cloud_ids_endpoint.this) == 0 && length(google_compute_packet_mirroring.this) == 0
    error_message = "Sin enable_cloud_ids no se debe crear ningún recurso."
  }

  assert {
    condition     = var.enable_cloud_ids == false
    error_message = "enable_cloud_ids debe ser false por defecto."
  }
}

run "salidas_nulas_cuando_esta_apagado" {
  command = apply

  assert {
    condition     = output.endpoint_id == null && output.endpoint_forwarding_rule == null && output.packet_mirroring_id == null
    error_message = "Las salidas deben ser null con Cloud IDS apagado."
  }
}

run "crea_endpoint_y_espejo" {
  command = plan

  variables {
    enable_cloud_ids     = true
    mirrored_subnetworks = ["projects/banorte-test-project/regions/us-central1/subnetworks/banorte-prod-net-app-primary"]
  }

  assert {
    condition     = google_cloud_ids_endpoint.this[0].name == "banorte-prod-net-ids" && google_cloud_ids_endpoint.this[0].location == "us-central1-a"
    error_message = "El endpoint no sigue la convención de nombres o la zona."
  }

  assert {
    condition     = google_cloud_ids_endpoint.this[0].severity == "MEDIUM"
    error_message = "La severidad por defecto debe ser MEDIUM."
  }

  assert {
    condition     = google_compute_packet_mirroring.this[0].region == "us-central1" && google_compute_packet_mirroring.this[0].name == "banorte-prod-net-ids-mirror"
    error_message = "El espejo debe estar en la región de la zona del endpoint."
  }

  assert {
    condition     = google_compute_packet_mirroring.this[0].network[0].url == var.network_id
    error_message = "El espejo debe pertenecer a la VPC indicada."
  }

  assert {
    condition     = length(google_compute_packet_mirroring.this[0].mirrored_resources[0].subnetworks) == 1
    error_message = "Debe espejarse la subred indicada."
  }

  assert {
    condition     = google_compute_packet_mirroring.this[0].filter[0].direction == "BOTH"
    error_message = "Por defecto se espeja el tráfico en ambas direcciones."
  }
}

run "espejo_apunta_al_endpoint" {
  command = apply

  variables {
    enable_cloud_ids = true
    mirrored_tags    = ["web"]
  }

  assert {
    condition     = google_compute_packet_mirroring.this[0].collector_ilb[0].url == google_cloud_ids_endpoint.this[0].endpoint_forwarding_rule
    error_message = "El colector del espejo debe ser la regla de reenvío del endpoint."
  }

  assert {
    condition     = output.endpoint_forwarding_rule != null && output.packet_mirroring_id != null
    error_message = "Las salidas deben exponer los recursos creados."
  }
}

run "zona_en_us_east4" {
  command = plan

  variables {
    enable_cloud_ids = true
    zone             = "us-east4-b"
    mirrored_tags    = ["web"]
  }

  assert {
    condition     = google_compute_packet_mirroring.this[0].region == "us-east4"
    error_message = "La región del espejo debe derivarse de la zona."
  }
}

run "rechaza_activar_sin_nada_que_espejar" {
  command = plan

  variables {
    enable_cloud_ids = true
  }

  expect_failures = [var.mirrored_tags]
}

run "rechaza_zona_fuera_de_regiones_permitidas" {
  command = plan

  variables {
    zone = "europe-west1-b"
  }

  expect_failures = [var.zone]
}

run "rechaza_severidad_invalida" {
  command = plan

  variables {
    severity = "ALTA"
  }

  expect_failures = [var.severity]
}

run "rechaza_entorno_invalido" {
  command = plan

  variables {
    environment = "common"
  }

  expect_failures = [var.environment]
}

run "rechaza_network_id_invalido" {
  command = plan

  variables {
    network_id = "banorte-prod-net-vpc"
  }

  expect_failures = [var.network_id]
}

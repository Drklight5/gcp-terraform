mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id          = "banorte-dev-data-prj"
  environment         = "dev"
  domain              = "data"
  network_id          = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  kms_key_id          = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-nfs"
  deletion_protection = false
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "apagado_por_defecto" {
  command = plan

  assert {
    condition     = length(google_filestore_instance.this) == 0
    error_message = "Sin enable_filestore no debe crearse la instancia."
  }

  assert {
    condition     = output.name == null && length(output.ip_addresses) == 0
    error_message = "Las salidas deben quedar vacías sin instancia."
  }
}

run "encendido" {
  command = plan

  variables {
    enable_filestore = true
  }

  assert {
    condition     = length(google_filestore_instance.this) == 1
    error_message = "Con enable_filestore debe crearse una instancia."
  }

  assert {
    condition     = google_filestore_instance.this[0].kms_key_name == var.kms_key_id
    error_message = "La instancia debe usar la llave CMEK."
  }

  assert {
    condition     = google_filestore_instance.this[0].networks[0].network == var.network_id && google_filestore_instance.this[0].networks[0].connect_mode == "PRIVATE_SERVICE_ACCESS"
    error_message = "La instancia debe usar la red recibida por acceso a servicios privados."
  }

  assert {
    condition     = google_filestore_instance.this[0].tier == "BASIC_HDD" && google_filestore_instance.this[0].file_shares[0].capacity_gb == 1024 && google_filestore_instance.this[0].location == "us-central1-a"
    error_message = "Los valores por defecto deben ser los mínimos y zonales."
  }

  assert {
    condition     = google_filestore_instance.this[0].deletion_protection_enabled == false
    error_message = "deletion_protection debe seguir la variable."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_filestore_instance.this[0].labels[k], "") != ""])
    error_message = "La instancia debe llevar las cinco etiquetas."
  }

  assert {
    condition     = google_filestore_instance.this[0].labels["managed_by"] == "terraform" && google_filestore_instance.this[0].name == "banorte-dev-data-nfs"
    error_message = "managed_by debe ser terraform y el nombre debe seguir la convención."
  }
}

run "rechaza_capacidad_menor_al_minimo" {
  command = plan

  variables {
    capacity_gb = 512
  }

  expect_failures = [var.capacity_gb]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { owner = "equipo-plataforma" }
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

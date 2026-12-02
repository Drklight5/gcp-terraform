mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id          = "banorte-dev-data-prj"
  environment         = "dev"
  domain              = "data"
  network_id          = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  kms_key_id          = "projects/banorte-dev-sec-kms/locations/us-central1/keyRings/banorte-dev-sec-kr/cryptoKeys/banorte-dev-sec-redis"
  deletion_protection = false
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "solo_red_privada" {
  command = plan

  assert {
    condition     = google_redis_instance.this.connect_mode == "PRIVATE_SERVICE_ACCESS"
    error_message = "La instancia debe conectarse por acceso a servicios privados."
  }

  assert {
    condition     = google_redis_instance.this.authorized_network == var.network_id
    error_message = "La instancia debe autorizar la red recibida."
  }
}

run "auth_tls_y_cmek" {
  command = plan

  assert {
    condition     = google_redis_instance.this.auth_enabled == true
    error_message = "AUTH debe estar activo."
  }

  assert {
    condition     = google_redis_instance.this.transit_encryption_mode == "SERVER_AUTHENTICATION"
    error_message = "El tránsito debe ir cifrado con TLS."
  }

  assert {
    condition     = google_redis_instance.this.customer_managed_key == var.kms_key_id
    error_message = "La instancia debe usar la llave CMEK."
  }

  assert {
    condition     = google_redis_instance.this.tier == "BASIC" && google_redis_instance.this.memory_size_gb == 1
    error_message = "Los valores por defecto deben ser los mínimos."
  }

  assert {
    condition     = google_redis_instance.this.deletion_protection == false
    error_message = "deletion_protection debe seguir la variable."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_redis_instance.this.labels[k], "") != ""])
    error_message = "La instancia debe llevar las cinco etiquetas."
  }

  assert {
    condition     = google_redis_instance.this.labels["managed_by"] == "terraform" && google_redis_instance.this.labels["env"] == "dev"
    error_message = "managed_by debe ser terraform y env debe coincidir con environment."
  }

  assert {
    condition     = google_redis_instance.this.name == "banorte-dev-data-redis"
    error_message = "La instancia no sigue la convención de nombres."
  }
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone", owner = "equipo-plataforma" }
  }

  expect_failures = [var.labels]
}

run "rechaza_red_sin_id_completo" {
  command = plan

  variables {
    network_id = "banorte-dev-net-vpc"
  }

  expect_failures = [var.network_id]
}

run "rechaza_llave_de_otra_region" {
  command = plan

  variables {
    kms_key_id = "projects/banorte-dev-sec-kms/locations/us-east4/keyRings/kr/cryptoKeys/k"
  }

  expect_failures = [var.kms_key_id]
}

run "rechaza_zona_de_otra_region" {
  command = plan

  variables {
    zone = "us-east4-a"
  }

  expect_failures = [var.zone]
}

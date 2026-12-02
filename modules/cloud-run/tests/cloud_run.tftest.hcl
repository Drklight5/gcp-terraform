mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id            = "banorte-common-lab-app"
  environment           = "dev"
  image                 = "us-docker.pkg.dev/cloudrun/container/hello:latest"
  service_account_email = "run@banorte-common-lab-app.iam.gserviceaccount.com"
  kms_key_id            = "projects/kms-prj/locations/us-central1/keyRings/ring/cryptoKeys/storage"
  network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id         = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  deletion_protection   = false
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "ingreso_interno" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.ingress == "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
    error_message = "El ingreso por defecto debe ser solo balanceador interno."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.name == "banorte-dev-app-run"
    error_message = "Nombre fuera de la convención."
  }
}

run "cmek_y_cuenta_propia" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].encryption_key == var.kms_key_id
    error_message = "El servicio debe cifrarse con la llave KMS."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].service_account == var.service_account_email
    error_message = "El servicio debe usar la cuenta de servicio propia."
  }
}

run "direct_vpc_egress" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].network == var.network_id
    error_message = "La red debe pasarse por ID completo."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].subnetwork == var.subnetwork_id
    error_message = "La subred debe pasarse por ID completo."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].vpc_access[0].egress == "ALL_TRAFFIC"
    error_message = "Toda la salida debe ir por la VPC."
  }
}

run "neg_serverless" {
  command = plan

  assert {
    condition     = google_compute_region_network_endpoint_group.this.network_endpoint_type == "SERVERLESS"
    error_message = "El NEG debe ser SERVERLESS."
  }

  assert {
    condition     = google_compute_region_network_endpoint_group.this.cloud_run[0].service == "banorte-dev-app-run"
    error_message = "El NEG debe apuntar al servicio."
  }
}

run "valores_pequenos_por_defecto" {
  command = plan

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].scaling[0].max_instance_count == 1 && google_cloud_run_v2_service.this.template[0].scaling[0].min_instance_count == 0
    error_message = "Escalado por defecto: 0 a 1 instancias."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].containers[0].resources[0].limits["memory"] == "512Mi"
    error_message = "Memoria por defecto de 512Mi."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      contains(keys(google_cloud_run_v2_service.this.labels), k)
    ])
    error_message = "El servicio debe llevar las 5 etiquetas."
  }

  assert {
    condition     = google_cloud_run_v2_service.this.labels["managed_by"] == "terraform" && google_cloud_run_v2_service.this.labels["env"] == "dev"
    error_message = "env y managed_by incorrectos."
  }
}

run "secretos_en_entorno" {
  command = plan

  variables {
    env_vars   = { MODO = "dev" }
    secret_env = { DB_PASSWORD = { secret = "banorte-dev-db-password" } }
  }

  assert {
    condition     = length(google_cloud_run_v2_service.this.template[0].containers[0].env) == 2
    error_message = "Debe haber una variable en claro y una desde Secret Manager."
  }
}

run "rechaza_ingreso_publico" {
  command = plan

  variables {
    ingress = "INGRESS_TRAFFIC_ALL"
  }

  expect_failures = [var.ingress]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "x" }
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

run "rechaza_region_invalida" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
}

# Shared VPC: el servicio vive en project_id y la red y la subred son del proyecto host.
run "shared_vpc_red_en_otro_proyecto" {
  command = plan

  variables {
    project_id    = "banorte-common-lab-app"
    network_id    = "projects/banorte-host-lab/global/networks/banorte-dev-net-vpc"
    subnetwork_id = "projects/banorte-host-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  }

  assert {
    condition     = google_cloud_run_v2_service.this.project == "banorte-common-lab-app" && google_compute_region_network_endpoint_group.this.project == "banorte-common-lab-app"
    error_message = "Servicio y NEG deben crearse en project_id."
  }

  assert {
    condition = (
      startswith(google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].network, "projects/banorte-host-lab/") &&
      startswith(google_cloud_run_v2_service.this.template[0].vpc_access[0].network_interfaces[0].subnetwork, "projects/banorte-host-lab/")
    )
    error_message = "Red y subred deben ser las del proyecto host, por ID completo."
  }
}

run "cuenta_de_servicio_por_variable" {
  command = plan

  variables {
    service_account_email = "otra@banorte-common-lab-app.iam.gserviceaccount.com"
  }

  assert {
    condition     = google_cloud_run_v2_service.this.template[0].service_account == "otra@banorte-common-lab-app.iam.gserviceaccount.com"
    error_message = "La cuenta de servicio debe venir de la variable."
  }
}

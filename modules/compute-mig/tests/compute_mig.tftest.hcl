mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id            = "banorte-common-lab-app"
  environment           = "dev"
  subnetwork_id         = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  disk_kms_key_id       = "projects/kms-prj/locations/us-central1/keyRings/ring/cryptoKeys/pd"
  service_account_email = "mig@banorte-common-lab-app.iam.gserviceaccount.com"
  network_tags          = ["app-mig"]
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "sin_ip_publica" {
  command = plan

  assert {
    condition     = length(google_compute_instance_template.this.network_interface) == 1
    error_message = "Debe haber exactamente una interfaz de red."
  }

  assert {
    condition     = length(google_compute_instance_template.this.network_interface[0].access_config) == 0
    error_message = "La plantilla no debe tener access_config (IP pública IPv4)."
  }

  assert {
    condition     = length(google_compute_instance_template.this.network_interface[0].ipv6_access_config) == 0
    error_message = "La plantilla no debe tener ipv6_access_config (IP pública IPv6)."
  }

  assert {
    condition     = google_compute_instance_template.this.can_ip_forward == false
    error_message = "can_ip_forward debe ser false."
  }
}

run "shielded_vm" {
  command = plan

  assert {
    condition = (
      google_compute_instance_template.this.shielded_instance_config[0].enable_secure_boot == true &&
      google_compute_instance_template.this.shielded_instance_config[0].enable_vtpm == true &&
      google_compute_instance_template.this.shielded_instance_config[0].enable_integrity_monitoring == true
    )
    error_message = "Shielded VM debe tener secure boot, vTPM e integrity monitoring."
  }
}

run "cmek_y_cuenta_propia" {
  command = plan

  assert {
    condition     = google_compute_instance_template.this.disk[0].disk_encryption_key[0].kms_key_self_link == var.disk_kms_key_id
    error_message = "El disco debe cifrarse con la llave KMS."
  }

  assert {
    condition     = google_compute_instance_template.this.service_account[0].email == var.service_account_email
    error_message = "La plantilla debe usar la cuenta de servicio propia."
  }

  assert {
    condition     = google_compute_instance_template.this.machine_type == "e2-small"
    error_message = "El tipo de máquina por defecto debe ser e2-small."
  }
}

run "subred_del_host_deducida_del_id" {
  command = plan

  assert {
    condition     = google_compute_instance_template.this.network_interface[0].subnetwork_project == "banorte-common-lab"
    error_message = "subnetwork_project debe deducirse del ID de la subred (proyecto host)."
  }
}

run "subnetwork_project_explicito" {
  command = plan

  variables {
    subnetwork_project = "otro-host-lab"
  }

  assert {
    condition     = google_compute_instance_template.this.network_interface[0].subnetwork_project == "otro-host-lab"
    error_message = "subnetwork_project explícito debe respetarse."
  }
}

run "autohealing_y_autoscaler" {
  command = plan

  assert {
    condition     = length(google_compute_region_instance_group_manager.this.auto_healing_policies) == 1
    error_message = "El MIG debe tener auto_healing_policies."
  }

  assert {
    condition     = google_compute_region_health_check.this.http_health_check[0].port == 80 && google_compute_region_health_check.this.log_config[0].enable == true
    error_message = "Health check propio mal configurado."
  }

  assert {
    condition     = google_compute_region_autoscaler.this.autoscaling_policy[0].min_replicas == 1 && google_compute_region_autoscaler.this.autoscaling_policy[0].max_replicas == 1
    error_message = "Por defecto debe haber una sola instancia."
  }

  assert {
    condition     = google_compute_region_instance_group_manager.this.name == "banorte-dev-app-mig"
    error_message = "Nombre fuera de la convención."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      contains(keys(google_compute_instance_template.this.labels), k)
    ])
    error_message = "La plantilla debe llevar las 5 etiquetas."
  }

  assert {
    condition     = google_compute_instance_template.this.labels["managed_by"] == "terraform" && google_compute_instance_template.this.labels["env"] == "dev"
    error_message = "env y managed_by incorrectos."
  }
}

run "startup_script_opcional" {
  command = plan

  variables {
    startup_script = "#!/bin/bash\necho hola"
  }

  assert {
    condition     = google_compute_instance_template.this.metadata["startup-script"] == "#!/bin/bash\necho hola" && google_compute_instance_template.this.metadata["enable-oslogin"] == "TRUE"
    error_message = "El script de arranque y OS Login deben aplicarse."
  }
}

run "rechaza_max_menor_que_min" {
  command = plan

  variables {
    min_replicas = 3
    max_replicas = 2
  }

  expect_failures = [var.max_replicas]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "x", owner = "y" }
  }

  expect_failures = [var.labels]
}

run "rechaza_region_invalida" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
}

run "rechaza_subred_sin_id_completo" {
  command = plan

  variables {
    subnetwork_id = "subred-app"
  }

  expect_failures = [var.subnetwork_id]
}

# Shared VPC: la plantilla vive en project_id y la subred es del proyecto host.
run "shared_vpc_subred_en_otro_proyecto" {
  command = plan

  variables {
    project_id         = "banorte-common-lab-app"
    subnetwork_id      = "projects/banorte-host-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
    subnetwork_project = "banorte-host-lab"
  }

  assert {
    condition     = google_compute_instance_template.this.project == "banorte-common-lab-app"
    error_message = "La plantilla debe crearse en project_id."
  }

  assert {
    condition     = google_compute_instance_template.this.network_interface[0].subnetwork_project == "banorte-host-lab" && google_compute_instance_template.this.network_interface[0].subnetwork_project != var.project_id
    error_message = "subnetwork_project debe ser el proyecto host, distinto de project_id."
  }

  assert {
    condition     = google_compute_instance_template.this.network_interface[0].subnetwork == var.subnetwork_id
    error_message = "La subred debe pasarse por ID completo."
  }

  assert {
    condition     = length(google_compute_instance_template.this.network_interface[0].access_config) == 0
    error_message = "Sigue sin IP pública."
  }
}

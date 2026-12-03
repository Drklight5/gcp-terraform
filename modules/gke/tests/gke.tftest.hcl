mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id                     = "banorte-common-lab-app"
  environment                    = "dev"
  network_id                     = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id                  = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-gke"
  database_encryption_kms_key_id = "projects/kms-prj/locations/us-central1/keyRings/ring/cryptoKeys/gke"
  boot_disk_kms_key_id           = "projects/kms-prj/locations/us-central1/keyRings/ring/cryptoKeys/pd"
  service_account_email          = "nodes@banorte-common-lab-app.iam.gserviceaccount.com"
  deletion_protection            = false
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "cluster_privado" {
  command = plan

  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_nodes == true
    error_message = "Los nodos deben ser privados."
  }

  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_endpoint == true
    error_message = "El endpoint debe ser privado por defecto."
  }

  assert {
    condition     = google_container_cluster.this.enable_shielded_nodes == true && google_container_cluster.this.release_channel[0].channel == "REGULAR"
    error_message = "Shielded Nodes y canal REGULAR son obligatorios."
  }

  assert {
    condition     = google_container_cluster.this.workload_identity_config[0].workload_pool == "banorte-common-lab-app.svc.id.goog"
    error_message = "Workload Identity mal configurado."
  }

  assert {
    condition     = google_container_cluster.this.binary_authorization[0].evaluation_mode == "PROJECT_SINGLETON_POLICY_ENFORCE"
    error_message = "Binary Authorization debe estar activo por defecto."
  }

  assert {
    condition     = google_container_cluster.this.location == "us-central1-a" && google_container_cluster.this.name == "banorte-dev-app-gke"
    error_message = "Por defecto el clúster es zonal y sigue la convención de nombres."
  }
}

run "llaves_kms" {
  command = plan

  assert {
    condition     = google_container_cluster.this.database_encryption[0].key_name == var.database_encryption_kms_key_id && google_container_cluster.this.database_encryption[0].state == "ENCRYPTED"
    error_message = "Los secrets deben cifrarse con la llave KMS."
  }

  assert {
    condition     = google_container_node_pool.this.node_config[0].boot_disk_kms_key == var.boot_disk_kms_key_id
    error_message = "El disco de los nodos debe usar la llave KMS."
  }
}

run "nodos_endurecidos" {
  command = plan

  assert {
    condition = (
      google_container_node_pool.this.node_config[0].shielded_instance_config[0].enable_secure_boot == true &&
      google_container_node_pool.this.node_config[0].shielded_instance_config[0].enable_integrity_monitoring == true
    )
    error_message = "Shielded VM debe estar activo en los nodos."
  }

  assert {
    condition     = google_container_node_pool.this.node_config[0].workload_metadata_config[0].mode == "GKE_METADATA"
    error_message = "Los nodos deben usar GKE_METADATA."
  }

  assert {
    condition     = google_container_node_pool.this.node_config[0].service_account == var.service_account_email
    error_message = "Los nodos deben usar la cuenta de servicio propia."
  }

  assert {
    condition     = google_container_node_pool.this.node_config[0].machine_type == "e2-medium" && google_container_node_pool.this.initial_node_count == 1
    error_message = "Los valores por defecto deben ser pequeños."
  }
}

run "etiquetas" {
  command = plan

  assert {
    condition = alltrue([
      for k in ["env", "app", "owner", "cost_center", "managed_by"] :
      contains(keys(google_container_cluster.this.resource_labels), k) &&
      contains(keys(google_container_node_pool.this.node_config[0].resource_labels), k)
    ])
    error_message = "Clúster y node pool deben llevar las 5 etiquetas."
  }

  assert {
    condition     = google_container_cluster.this.resource_labels["managed_by"] == "terraform" && google_container_cluster.this.resource_labels["env"] == "dev"
    error_message = "env y managed_by incorrectos."
  }
}

run "regional" {
  command = plan

  variables {
    regional = true
  }

  assert {
    condition     = google_container_cluster.this.location == "us-central1"
    error_message = "El clúster regional debe usar la región."
  }
}

run "backup_apagado_por_defecto" {
  command = plan

  assert {
    condition     = length(google_gke_backup_backup_plan.this) == 0
    error_message = "El plan de backup debe estar apagado por defecto."
  }
}

run "backup_activo" {
  command = plan

  variables {
    enable_backup_plan = true
    backup_kms_key_id  = "projects/kms-prj/locations/us-central1/keyRings/ring/cryptoKeys/gke"
  }

  assert {
    condition     = google_gke_backup_backup_plan.this[0].backup_config[0].encryption_key[0].gcp_kms_encryption_key == var.backup_kms_key_id
    error_message = "El respaldo debe cifrarse con la llave KMS."
  }
}

run "backup_sin_llave" {
  command = plan

  variables {
    enable_backup_plan = true
  }

  expect_failures = [google_container_cluster.this]
}

run "rechaza_master_cidr_27" {
  command = plan

  variables {
    master_ipv4_cidr_block = "172.16.0.0/27"
  }

  expect_failures = [var.master_ipv4_cidr_block]
}

run "rechaza_region_fuera_de_lista" {
  command = plan

  variables {
    region = "europe-west1"
  }

  expect_failures = [var.region]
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

run "rechaza_subred_sin_id_completo" {
  command = plan

  variables {
    subnetwork_id = "subred-gke"
  }

  expect_failures = [var.subnetwork_id]
}

run "rechaza_max_menor_que_min" {
  command = plan

  variables {
    min_node_count = 3
    max_node_count = 2
  }

  expect_failures = [var.max_node_count]
}

# Shared VPC: el clúster vive en project_id y la red y la subred son del proyecto host.
run "shared_vpc_red_en_otro_proyecto" {
  command = plan

  variables {
    project_id    = "banorte-common-lab-app"
    network_id    = "projects/banorte-host-lab/global/networks/banorte-dev-net-vpc"
    subnetwork_id = "projects/banorte-host-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-gke"
  }

  assert {
    condition     = google_container_cluster.this.project == "banorte-common-lab-app"
    error_message = "El clúster debe crearse en project_id."
  }

  assert {
    condition = (
      startswith(google_container_cluster.this.network, "projects/banorte-host-lab/") &&
      startswith(google_container_cluster.this.subnetwork, "projects/banorte-host-lab/") &&
      !startswith(google_container_cluster.this.network, "projects/${var.project_id}/")
    )
    error_message = "Red y subred deben ser las del proyecto host, por ID completo."
  }

  assert {
    condition     = google_container_cluster.this.workload_identity_config[0].workload_pool == "banorte-common-lab-app.svc.id.goog"
    error_message = "El pool de Workload Identity debe ser el del proyecto de servicio."
  }
}

run "rangos_secundarios_y_cuenta_por_variable" {
  command = plan

  variables {
    pods_range_name         = "mis-pods"
    services_range_name     = "mis-servicios"
    enable_private_endpoint = false
    min_node_count          = 1
    max_node_count          = 3
    service_account_email   = "otra@banorte-common-lab-app.iam.gserviceaccount.com"
  }

  assert {
    condition = (
      google_container_cluster.this.ip_allocation_policy[0].cluster_secondary_range_name == "mis-pods" &&
      google_container_cluster.this.ip_allocation_policy[0].services_secondary_range_name == "mis-servicios"
    )
    error_message = "Los nombres de los rangos secundarios deben venir de variables."
  }

  assert {
    condition     = google_container_cluster.this.private_cluster_config[0].enable_private_endpoint == false && google_container_cluster.this.private_cluster_config[0].enable_private_nodes == true
    error_message = "El endpoint es configurable pero los nodos siguen privados."
  }

  assert {
    condition     = google_container_node_pool.this.autoscaling[0].max_node_count == 3 && google_container_node_pool.this.node_config[0].service_account == "otra@banorte-common-lab-app.iam.gserviceaccount.com"
    error_message = "Autoescalado y cuenta de servicio deben venir de variables."
  }
}

# La política de la organización constraints/compute.requireShieldedVm también evalúa el pool
# por defecto, que GKE crea antes de borrarlo.
run "pool_por_defecto_con_secure_boot" {
  command = plan

  assert {
    condition = (
      google_container_cluster.this.node_config[0].shielded_instance_config[0].enable_secure_boot == true &&
      google_container_cluster.this.node_config[0].shielded_instance_config[0].enable_integrity_monitoring == true
    )
    error_message = "El pool por defecto debe tener Secure Boot e integridad: la política requireShieldedVm lo exige."
  }

  assert {
    condition     = google_container_cluster.this.node_config[0].boot_disk_kms_key == var.boot_disk_kms_key_id && google_container_cluster.this.node_config[0].service_account == var.service_account_email
    error_message = "El pool por defecto debe usar la llave CMEK y la cuenta de servicio de los nodos."
  }
}

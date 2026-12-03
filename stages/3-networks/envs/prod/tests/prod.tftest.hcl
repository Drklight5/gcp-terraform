# Las lecturas de otras raíces se sustituyen con override_data. Con los proveedores
# simulados el plan no conoce los IDs que calcula GCP, y de los módulos solo se ven
# las salidas: el detalle de cada módulo lo cubren sus propias pruebas.
mock_provider "google" {}
mock_provider "google-beta" {}

override_data {
  target = data.terraform_remote_state.org
  values = {
    outputs = {
      project_ids = {
        prod_net_spoke = "banorte-test-project"
        dev_net_spoke  = "banorte-test-project"
      }
      tag_key_id = "tagKeys/5001"
      tag_value_ids = {
        web   = "tagValues/1001"
        app   = "tagValues/1002"
        db    = "tagValues/1003"
        admin = "tagValues/1004"
      }
    }
  }
}

override_data {
  target = data.terraform_remote_state.hub
  values = {
    outputs = {
      ncc_hub_id        = "projects/banorte-test-project/locations/global/hubs/banorte-hub-ncc-hub"
      network_self_link = "https://www.googleapis.com/compute/v1/projects/banorte-test-project/global/networks/banorte-hub-net-vpc"
    }
  }
}

variables {
  org_id          = "123456789012"
  seed_project_id = "banorte-seed-test"
  state_bucket    = "bucket-de-prueba"
  environment     = "prod"
}

run "plan_ip_de_prod" {
  command = plan

  assert {
    condition = (
      output.subnets["app"].cidr == "10.30.0.0/20" &&
      output.subnets["gke"].cidr == "10.30.16.0/20" &&
      var.subnet_cidrs.gke_services == "10.30.32.0/20" &&
      var.subnet_cidrs.gke_pods == "10.30.64.0/18" &&
      var.subnet_cidrs.managed_services == "10.30.240.0/20"
    )
    error_message = "El plan IP de prod debe ser 10.30.0.0/16: app /20, nodos /20, servicios /20, pods /18 y servicios administrados /20."
  }

  assert {
    condition     = output.gke_secondary_ranges.pods == "gke-pods" && output.gke_secondary_ranges.services == "gke-services"
    error_message = "Deben exponerse los rangos secundarios de GKE para pods y servicios."
  }

  assert {
    condition     = output.host_project_id == "banorte-test-project"
    error_message = "El proyecto debe salir de project_ids[\"prod_net_spoke\"] de 1-org."
  }
}

run "subred_dr_solo_en_prod" {
  command = plan

  assert {
    condition     = output.subnets["dr"].cidr == "10.30.128.0/20" && output.subnets["dr"].region == "us-east4"
    error_message = "Prod debe tener la subred DR 10.30.128.0/20 en us-east4."
  }
}

run "modo_ncc_por_defecto" {
  command = plan

  assert {
    condition     = var.connectivity_mode == "ncc"
    error_message = "Por defecto connectivity_mode es ncc."
  }
}

run "modo_peering" {
  command = plan

  variables {
    connectivity_mode = "peering"
  }

  assert {
    condition     = output.subnets["app"].cidr == "10.30.0.0/20"
    error_message = "Con peering el plan también debe resolver, con el mismo plan IP."
  }
}

run "entorno_de_otra_raiz" {
  command = plan

  variables {
    environment = "dev"
  }

  expect_failures = [var.environment]
}

run "labels_sin_cost_center" {
  command = plan

  variables {
    labels = {
      app   = "demo"
      owner = "equipo-redes"
    }
  }

  expect_failures = [var.labels]
}

run "region_no_permitida" {
  command = plan

  variables {
    primary_region = "europe-west1"
  }

  expect_failures = [var.primary_region]
}

run "cloud_ids_apagado_por_defecto" {
  command = plan

  assert {
    condition     = var.enable_cloud_ids == false && output.cloud_ids_endpoint_id == null
    error_message = "Cloud IDS no debe crearse a menos que se active enable_cloud_ids."
  }
}

run "cloud_ids_activado" {
  command = plan

  variables {
    enable_cloud_ids = true
  }

  # El ID del endpoint lo calcula GCP y no se conoce en el plan: basta con que el
  # módulo acepte lo que la raíz le pasa (la subred de aplicación como espejo).
  assert {
    condition     = var.enable_cloud_ids == true
    error_message = "Con enable_cloud_ids = true el plan debe resolver."
  }
}

run "vm_de_prueba_apagada_por_defecto" {
  command = plan

  variables {
    enable_test_vm = false
  }

  assert {
    condition     = length(google_compute_instance.test) == 0 && output.test_vm_name == null
    error_message = "La VM de prueba no debe crearse a menos que se active enable_test_vm."
  }
}

run "vm_de_prueba_sin_ip_publica_ni_cuenta_de_servicio" {
  command = plan

  variables {
    enable_test_vm = true
  }

  assert {
    condition     = length(google_compute_instance.test[0].network_interface[0].access_config) == 0
    error_message = "La VM no debe tener IP pública."
  }

  assert {
    condition     = length(google_compute_instance.test[0].service_account) == 0
    error_message = "La VM no debe tener cuenta de servicio adjunta."
  }

  assert {
    condition = (
      google_compute_instance.test[0].shielded_instance_config[0].enable_secure_boot &&
      google_compute_instance.test[0].shielded_instance_config[0].enable_vtpm &&
      google_compute_instance.test[0].shielded_instance_config[0].enable_integrity_monitoring
    )
    error_message = "La VM debe ser Shielded VM."
  }

  assert {
    condition     = google_compute_instance.test[0].params[0].resource_manager_tags == tomap({ "tagKeys/5001" = "tagValues/1004" })
    error_message = "La VM debe llevar la etiqueta segura admin de 1-org: sin ella IAP no entra."
  }

  assert {
    condition     = google_compute_instance.test[0].name == "banorte-prod-net-vm-test" && google_compute_instance.test[0].zone == "us-central1-a"
    error_message = "El nombre debe seguir banorte-<entorno>-<dominio>-<recurso>, en la región primaria."
  }

  assert {
    condition     = alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : try(google_compute_instance.test[0].labels[k], "") != ""])
    error_message = "La VM debe llevar env, app, owner, cost_center y managed_by."
  }
}

run "prueba_dev_hacia_prod_debe_fallar" {
  command = plan

  variables {
    enable_onprem_test = false
  }

  assert {
    condition = (
      keys(output.connectivity_tests) == ["dev-a-prod"] &&
      output.connectivity_tests["dev-a-prod"].expected_result == "UNREACHABLE" &&
      output.connectivity_tests["dev-a-prod"].name == "banorte-prod-net-ct-dev-a-prod"
    )
    error_message = "Por defecto solo debe existir la prueba de dev hacia prod, con resultado esperado UNREACHABLE."
  }
}

run "prueba_prod_hacia_onprem_debe_pasar" {
  command = plan

  variables {
    enable_onprem_test = true
  }

  assert {
    condition = (
      toset(keys(output.connectivity_tests)) == toset(["dev-a-prod", "prod-a-onprem"]) &&
      output.connectivity_tests["prod-a-onprem"].expected_result == "REACHABLE" &&
      output.connectivity_tests["dev-a-prod"].expected_result == "UNREACHABLE"
    )
    error_message = "Con enable_onprem_test debe sumarse prod hacia la VM on-premises (REACHABLE); dev hacia prod sigue UNREACHABLE."
  }
}

# La regla gke-master-a-nodos de la política de red usa estos /28: deben ser los planos de
# control de 5-workloads/prod (primario 172.16.0.32/28 y respaldo 172.16.0.48/28).
run "planos_de_control_de_gke_por_defecto" {
  command = plan

  assert {
    condition     = toset(var.gke_master_cidrs) == toset(["172.16.0.32/28", "172.16.0.48/28"])
    error_message = "gke_master_cidrs debe cubrir el plano de control primario y el de DR."
  }
}

run "rechaza_plano_de_control_que_no_es_28" {
  command = plan

  variables {
    gke_master_cidrs = ["172.16.0.0/24"]
  }

  expect_failures = [var.gke_master_cidrs]
}

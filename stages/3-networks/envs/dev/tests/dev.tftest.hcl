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
        dev_net_spoke = "banorte-test-project"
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
  environment     = "dev"
}

run "plan_ip_de_dev" {
  command = plan

  assert {
    condition = (
      output.subnets["app"].cidr == "10.10.0.0/20" &&
      output.subnets["gke"].cidr == "10.10.16.0/20" &&
      var.subnet_cidrs.gke_services == "10.10.32.0/20" &&
      var.subnet_cidrs.gke_pods == "10.10.64.0/18" &&
      var.subnet_cidrs.managed_services == "10.10.240.0/20"
    )
    error_message = "El plan IP de dev debe ser 10.10.0.0/16: app /20, nodos /20, servicios /20, pods /18 y servicios administrados /20."
  }

  assert {
    condition     = output.gke_secondary_ranges.pods == "gke-pods" && output.gke_secondary_ranges.services == "gke-services"
    error_message = "Deben exponerse los rangos secundarios de GKE para pods y servicios."
  }

  assert {
    condition     = output.host_project_id == "banorte-test-project"
    error_message = "El proyecto debe salir de project_ids[\"dev_net_spoke\"] de 1-org."
  }
}

run "sin_subred_dr" {
  command = plan

  assert {
    condition     = !contains(keys(output.subnets), "dr")
    error_message = "dev no tiene subred DR."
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
    condition     = output.subnets["app"].cidr == "10.10.0.0/20"
    error_message = "Con peering el plan también debe resolver, con el mismo plan IP."
  }
}

run "entorno_de_otra_raiz" {
  command = plan

  variables {
    environment = "qa"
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

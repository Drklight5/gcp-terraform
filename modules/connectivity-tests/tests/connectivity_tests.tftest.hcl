mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id  = "banorte-test-project"
  environment = "prod"
  labels = {
    env         = "prod"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
  connectivity_tests = {
    prod-a-onprem = {
      port = 443
      source = {
        instance = "projects/banorte-test-project/zones/us-central1-a/instances/banorte-prod-app-vm"
      }
      destination = {
        ip_address = "192.168.0.10"
        network    = "projects/banorte-test-project/global/networks/banorte-onprem-sim-vpc"
      }
    }
    dev-no-llega-a-prod = {
      port = 5432
      source = {
        instance = "projects/banorte-test-project/zones/us-central1-a/instances/banorte-dev-app-vm"
      }
      destination = {
        ip_address = "10.30.0.10"
        network    = "projects/banorte-test-project/global/networks/banorte-prod-net-vpc"
      }
      expected_result = "UNREACHABLE"
    }
  }
}

run "crea_una_prueba_por_entrada" {
  command = plan

  assert {
    condition     = toset(keys(google_network_management_connectivity_test.this)) == toset(["prod-a-onprem", "dev-no-llega-a-prod"])
    error_message = "Debe crearse una prueba por cada entrada de connectivity_tests."
  }

  assert {
    condition     = google_network_management_connectivity_test.this["prod-a-onprem"].name == "banorte-prod-net-ct-prod-a-onprem"
    error_message = "El nombre no sigue la convención banorte-<entorno>-<dominio>-<recurso>."
  }

  assert {
    condition     = google_network_management_connectivity_test.this["prod-a-onprem"].protocol == "TCP"
    error_message = "El protocolo por defecto debe ser TCP."
  }
}

run "origen_destino_y_puerto" {
  command = plan

  assert {
    condition     = google_network_management_connectivity_test.this["prod-a-onprem"].source[0].instance == "projects/banorte-test-project/zones/us-central1-a/instances/banorte-prod-app-vm"
    error_message = "El origen debe ser la VM indicada."
  }

  assert {
    condition     = google_network_management_connectivity_test.this["prod-a-onprem"].destination[0].ip_address == "192.168.0.10" && google_network_management_connectivity_test.this["prod-a-onprem"].destination[0].port == 443
    error_message = "El destino debe llevar la IP y el puerto indicados."
  }
}

run "etiquetas_obligatorias_y_resultado_esperado" {
  command = plan

  assert {
    condition = alltrue([
      for t in values(google_network_management_connectivity_test.this) :
      alltrue([for k in ["env", "app", "owner", "cost_center", "managed_by"] : contains(keys(t.labels), k)])
    ])
    error_message = "Cada prueba debe llevar las cinco etiquetas obligatorias."
  }

  assert {
    condition     = alltrue([for t in values(google_network_management_connectivity_test.this) : t.labels["managed_by"] == "terraform"])
    error_message = "managed_by debe ser terraform."
  }

  assert {
    condition     = google_network_management_connectivity_test.this["prod-a-onprem"].labels["expected_result"] == "reachable" && google_network_management_connectivity_test.this["dev-no-llega-a-prod"].labels["expected_result"] == "unreachable"
    error_message = "El resultado esperado debe quedar en la etiqueta expected_result."
  }
}

run "managed_by_se_fuerza_a_terraform" {
  command = plan

  variables {
    labels = {
      env         = "prod"
      app         = "landing-zone"
      owner       = "equipo-redes"
      cost_center = "0000"
      managed_by  = "manual"
    }
  }

  assert {
    condition     = alltrue([for t in values(google_network_management_connectivity_test.this) : t.labels["managed_by"] == "terraform"])
    error_message = "managed_by debe forzarse a terraform aunque se pase otro valor."
  }
}

run "salidas_exponen_resultados_esperados" {
  command = apply

  assert {
    condition     = output.expected_results["prod-a-onprem"] == "REACHABLE" && output.expected_results["dev-no-llega-a-prod"] == "UNREACHABLE"
    error_message = "expected_results debe exponer el resultado esperado por prueba."
  }

  assert {
    condition     = length(output.test_ids) == 2 && length(output.test_names) == 2
    error_message = "Debe haber un ID y un nombre por prueba."
  }
}

run "sin_pruebas_no_crea_nada" {
  command = plan

  variables {
    connectivity_tests = {}
  }

  assert {
    condition     = length(google_network_management_connectivity_test.this) == 0
    error_message = "Sin pruebas no se debe crear ningún recurso."
  }
}

run "destino_fqdn_con_udp" {
  command = plan

  variables {
    connectivity_tests = {
      dns = {
        protocol = "UDP"
        port     = 53
        source = {
          ip_address = "10.10.0.5"
          network    = "projects/banorte-test-project/global/networks/banorte-dev-net-vpc"
        }
        destination = {
          fqdn = "corp.local"
        }
      }
    }
  }

  assert {
    condition     = google_network_management_connectivity_test.this["dns"].destination[0].fqdn == "corp.local" && google_network_management_connectivity_test.this["dns"].protocol == "UDP"
    error_message = "El destino puede ser un FQDN con UDP."
  }
}

run "rechaza_labels_sin_owner" {
  command = plan

  variables {
    labels = { env = "prod", app = "landing-zone", cost_center = "0000" }
  }

  expect_failures = [var.labels]
}

run "rechaza_resultado_esperado_invalido" {
  command = plan

  variables {
    connectivity_tests = {
      mala = {
        port            = 443
        source          = { ip_address = "10.0.0.1" }
        destination     = { ip_address = "10.0.0.2" }
        expected_result = "OK"
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

run "rechaza_puerto_fuera_de_rango" {
  command = plan

  variables {
    connectivity_tests = {
      mala = {
        port        = 70000
        source      = { ip_address = "10.0.0.1" }
        destination = { ip_address = "10.0.0.2" }
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

run "rechaza_icmp_con_puerto" {
  command = plan

  variables {
    connectivity_tests = {
      mala = {
        protocol    = "ICMP"
        port        = 8
        source      = { ip_address = "10.0.0.1" }
        destination = { ip_address = "10.0.0.2" }
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

run "rechaza_origen_sin_instancia_ni_ip" {
  command = plan

  variables {
    connectivity_tests = {
      mala = {
        port        = 443
        source      = {}
        destination = { ip_address = "10.0.0.2" }
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

run "rechaza_ip_invalida" {
  command = plan

  variables {
    connectivity_tests = {
      mala = {
        port        = 443
        source      = { ip_address = "10.0.0.999" }
        destination = { ip_address = "10.0.0.2" }
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

run "rechaza_nombre_de_prueba_invalido" {
  command = plan

  variables {
    connectivity_tests = {
      "Prueba 1" = {
        port        = 443
        source      = { ip_address = "10.0.0.1" }
        destination = { ip_address = "10.0.0.2" }
      }
    }
  }

  expect_failures = [var.connectivity_tests]
}

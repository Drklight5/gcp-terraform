provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

module "connectivity_tests" {
  source = "../.."

  project_id  = "banorte-common-lab"
  environment = "prod"

  connectivity_tests = {
    prod-a-onprem = {
      description = "Prod llega al on-premises simulado por HTTPS."
      port        = 443
      source = {
        instance = "projects/banorte-common-lab/zones/us-central1-a/instances/banorte-prod-app-vm"
      }
      destination = {
        ip_address = "192.168.0.10"
        network    = "projects/banorte-common-lab/global/networks/banorte-onprem-sim-vpc"
      }
      expected_result = "REACHABLE"
    }
    dev-no-llega-a-prod = {
      description = "Dev no debe llegar a prod."
      port        = 5432
      source = {
        instance = "projects/banorte-common-lab/zones/us-central1-a/instances/banorte-dev-app-vm"
      }
      destination = {
        ip_address = "10.30.0.10"
        network    = "projects/banorte-common-lab/global/networks/banorte-prod-net-vpc"
      }
      expected_result = "UNREACHABLE"
    }
  }

  labels = {
    env         = "prod"
    app         = "landing-zone"
    owner       = "equipo-redes"
    cost_center = "0000"
  }
}

output "expected_results" {
  value = module.connectivity_tests.expected_results
}

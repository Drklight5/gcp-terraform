provider "google" {
  project = "banorte-dev-app-prj"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-dev-app-prj"
  region  = "us-central1"
}

module "cloud_armor" {
  source = "../../../cloud-armor"

  project_id  = "banorte-dev-app-prj"
  environment = "dev"
}

module "load_balancer" {
  source = "../.."

  project_id  = "banorte-dev-app-prj"
  environment = "dev"

  ssl_mode           = "self_signed"
  security_policy_id = module.cloud_armor.id

  backends = {
    run = {
      group      = "projects/banorte-dev-app-prj/regions/us-central1/networkEndpointGroups/banorte-dev-app-run-neg"
      serverless = true
    }
    mig = {
      group = "https://www.googleapis.com/compute/v1/projects/banorte-dev-app-prj/regions/us-central1/instanceGroups/banorte-dev-app-mig"
      paths = ["/vm", "/vm/*"]
    }
  }
  default_backend = "run"

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "url" {
  value = module.load_balancer.external_url
}

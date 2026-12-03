provider "google" {
  project = "banorte-dev-app-prj"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-dev-app-prj"
  region  = "us-central1"
}

module "cloud_armor" {
  source = "../.."

  project_id  = "banorte-dev-app-prj"
  environment = "dev"

  owasp_sensitivity = 1
  rate_limit = {
    count        = 100
    interval_sec = 60
  }
}

output "security_policy_id" {
  value = module.cloud_armor.id
}

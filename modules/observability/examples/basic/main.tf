provider "google" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

provider "google-beta" {
  project = "banorte-common-lab-app"
  region  = "us-central1"
}

module "observability" {
  source = "../.."

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  notification_emails = ["ops@example.com"]

  enable_mig_alerts   = true
  enable_sql_alerts   = true
  enable_lb_alerts    = true
  enable_armor_alerts = true
  enable_uptime_check = true

  lb_url_map_name   = "banorte-dev-app-lb-urlmap"
  armor_policy_name = "banorte-dev-app-armor"
  uptime_host       = "203.0.113.10"

  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

output "alert_policies" {
  value = module.observability.alert_policy_ids
}

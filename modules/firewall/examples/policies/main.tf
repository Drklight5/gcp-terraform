provider "google" {
  project = "banorte-common-lab"
  region  = "us-central1"
}

# Etiquetas de toda la organización (network = null) y las dos políticas.
module "firewall" {
  source = "../.."

  parent      = "organizations/000000000000"
  environment = "dev"
  domain      = "net"

  enable_hierarchical_policy  = true
  hierarchical_default_action = "goto_next"
  iap_target_tags             = ["admin"]
  onprem_allowed_tags         = ["web", "admin"]

  enable_network_policy = true
  project_id            = "banorte-common-lab"
  network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  egress_allowed_fqdns  = ["*.googleapis.com"]

  network_rules = {
    web-a-app = {
      description = "Los servidores web llegan a la aplicación."
      priority    = 1000
      source_tags = ["web"]
      target_tags = ["app"]
      ports       = ["8080"]
    }
    app-a-db = {
      description = "La aplicación llega a la base de datos."
      priority    = 1100
      source_tags = ["app"]
      target_tags = ["db"]
      ports       = ["5432"]
    }
  }
}

output "hierarchical_policy_id" {
  value = module.firewall.hierarchical_policy_id
}

output "network_policy_id" {
  value = module.firewall.network_policy_id
}

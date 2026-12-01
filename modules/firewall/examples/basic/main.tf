provider "google" {
  project = "banorte-dev-net-host"
  region  = "us-central1"
}

module "firewall" {
  source = "../.."

  parent      = "organizations/000000000000"
  network     = "banorte-dev-net-host/banorte-dev-net-vpc"
  environment = "dev"
  domain      = "net"

  tag_values = {
    web   = "Servidores web."
    app   = "Servidores de aplicación."
    db    = "Bases de datos."
    admin = "Hosts de administración."
  }
}

output "tag_value_ids" {
  value = module.firewall.tag_value_ids
}

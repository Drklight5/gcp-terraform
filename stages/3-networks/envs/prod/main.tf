# El proyecto semilla es el proyecto de cuota y de facturación de las APIs.
provider "google" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

provider "google-beta" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

locals {
  # Etiquetas completas (env, app, owner, cost_center, managed_by) para todo recurso que las acepte.
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })
}

module "spoke" {
  source = "../../../../modules/network-spoke"

  project_id             = local.project_id
  environment            = var.environment
  primary_region         = var.primary_region
  dr_region              = var.dr_region
  subnet_cidrs           = var.subnet_cidrs
  onprem_cidrs           = var.onprem_cidrs
  connectivity_mode      = var.connectivity_mode
  hub_ncc_hub_id         = local.hub_ncc_hub_id
  hub_network_self_link  = local.hub_network_self_link
  enable_shared_vpc_host = false
  labels                 = local.labels
}

# Política de red de la VPC. Las etiquetas son las de 1-org (existing_tag_value_ids):
# el módulo no crea llave ni valores. La entrada que la política jerárquica del hub
# no resuelve (goto_next) se evalúa aquí; lo que ninguna regla permite se niega.
module "firewall" {
  source = "../../../../modules/firewall"

  parent                 = "organizations/${var.org_id}"
  environment            = var.environment
  domain                 = "net"
  existing_tag_value_ids = local.tag_value_ids

  enable_network_policy = true
  project_id            = local.project_id
  network_id            = module.spoke.network_id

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
    # El plano de control de GKE (red de peering de Google) llega a los nodos: webhooks,
    # exec y métricas. Con Shared VPC GKE no puede crear estas reglas por su cuenta.
    gke-master-a-nodos = {
      description = "El plano de control de GKE llega a los nodos."
      priority    = 1200
      ip_ranges   = var.gke_master_cidrs
      ports       = ["443", "10250"]
    }
  }
}

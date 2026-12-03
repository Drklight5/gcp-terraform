# ---------------------------------------------------------------------------
# Borde: Cloud Armor y balanceadores. El global lleva la política de Cloud Armor; el
# interno es opcional (enable_internal_lb).
# ---------------------------------------------------------------------------
locals {
  lb_enabled = var.enable_external_lb || var.enable_internal_lb

  # Backends que existen según lo que está encendido. Cloud Run recibe lo que no coincide
  # con ninguna ruta; la MIG, solo /vm. GKE no entra: sus servicios se publican con el
  # controlador de Gateway o con NEG autónomos, dentro del clúster.
  lb_backends = merge(
    var.enable_cloud_run ? {
      run = { group = module.cloud_run[0].neg_id, serverless = true }
    } : {},
    var.enable_mig ? {
      mig = { group = module.mig[0].instance_group, paths = ["/vm", "/vm/*"] }
    } : {},
  )

  lb_default_backend = var.enable_cloud_run ? "run" : (var.enable_mig ? "mig" : null)
}

module "cloud_armor" {
  count  = var.enable_cloud_armor && var.enable_external_lb ? 1 : 0
  source = "../../../../modules/cloud-armor"

  project_id  = local.project_id
  environment = var.environment

  owasp_sensitivity = var.armor_owasp_sensitivity
  preview           = var.armor_preview
  rate_limit        = var.armor_rate_limit
}

module "load_balancer" {
  count  = local.lb_enabled ? 1 : 0
  source = "../../../../modules/load-balancer"

  project_id  = local.project_id
  environment = var.environment
  region      = var.primary_region

  enable_external = var.enable_external_lb
  enable_internal = var.enable_internal_lb

  ssl_mode           = var.ssl_mode
  domains            = var.lb_domains
  security_policy_id = try(module.cloud_armor[0].id, null)

  backends        = local.lb_backends
  default_backend = local.lb_default_backend

  network_id    = local.network_id
  subnetwork_id = local.app_subnet_id

  labels = local.labels
}

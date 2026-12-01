# Sink de auditoría de la organización hacia el proyecto de logging.
module "log_export" {
  source = "../../modules/log-export"

  org_id             = var.org_id
  logging_project_id = module.projects[local.project_key["common_logging"]].project_id
  environment        = "common"
  domain             = "log"
  location           = var.primary_region
  retention_days     = var.log_retention_days
  locked             = var.log_bucket_locked

  # logging.googleapis.com debe estar habilitada en el proyecto.
  depends_on = [module.projects]
}

# Etiquetas seguras de firewall para toda la organización. Las políticas que las
# usan se crean en la etapa 3.
module "firewall_tags" {
  source = "../../modules/firewall"

  parent      = local.parent
  environment = "common"
  domain      = "net"
}

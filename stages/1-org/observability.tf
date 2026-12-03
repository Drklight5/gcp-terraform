# Alertas de organización: túnel de VPN caído (proyecto con los túneles), dashboard de la VPN,
# y avisos a Pub/Sub de los cambios de recursos y de los hallazgos de SCC. Las alertas de cada
# entorno (CPU, Cloud SQL, balanceador, Cloud Armor) viven en 5-workloads.
module "observability" {
  source = "../../modules/observability"

  # Los túneles los crea 3-networks/hub en el proyecto del hub.
  project_id  = module.projects[local.project_key["common_net_hub"]].project_id
  environment = "common"

  labels              = var.labels
  notification_emails = var.alert_emails

  enable_vpn_alerts = true

  # Los temas de Pub/Sub van en el proyecto de logging.
  org_id                  = var.org_id
  pubsub_project_id       = module.projects[local.project_key["common_logging"]].project_id
  enable_asset_feed       = var.enable_asset_feed
  enable_scc_notification = var.enable_scc_notification

  # monitoring.googleapis.com, pubsub.googleapis.com y cloudasset.googleapis.com deben
  # estar habilitadas en los proyectos.
  depends_on = [module.projects]
}

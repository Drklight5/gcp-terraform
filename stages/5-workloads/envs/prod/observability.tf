# ---------------------------------------------------------------------------
# Observabilidad del entorno: alertas de CPU, Cloud SQL, balanceador y Cloud Armor,
# uptime check contra el balanceador y dashboard. La alerta de la VPN y los avisos de
# la organización viven en 1-org. Slack se agrega a mano en la consola.
# ---------------------------------------------------------------------------
module "observability" {
  count  = var.enable_observability ? 1 : 0
  source = "../../../../modules/observability"

  project_id      = local.project_id
  environment     = var.environment
  workload_domain = "app"

  labels              = var.labels
  notification_emails = var.alert_emails

  enable_mig_alerts = var.enable_mig
  enable_gke_alerts = var.enable_gke
  enable_sql_alerts = var.enable_cloud_sql

  enable_lb_alerts    = var.enable_external_lb
  enable_armor_alerts = var.enable_external_lb && var.enable_cloud_armor
  enable_uptime_check = var.enable_external_lb

  lb_url_map_name   = try(module.load_balancer[0].external_url_map_name, null)
  armor_policy_name = try(module.cloud_armor[0].name, null)
  uptime_host       = try(module.load_balancer[0].external_ip_address, null)

  # El balanceador usa el certificado autofirmado de la demo; con uno real, validarlo.
  uptime_validate_ssl = var.ssl_mode == "managed"
}

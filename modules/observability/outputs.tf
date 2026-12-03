output "notification_channel_ids" {
  description = "IDs de los canales de correo, por dirección."
  value       = { for e, c in google_monitoring_notification_channel.email : e => c.id }
}

output "alert_policy_ids" {
  description = "IDs de las políticas de alerta, por nombre corto (mig-cpu, gke-cpu, sql-down, sql-replica-lag, vpn-down, lb-5xx, armor-blocks, lb-uptime)."
  value       = { for k, p in google_monitoring_alert_policy.this : k => p.id }
}

output "uptime_check_id" {
  description = "ID del uptime check del balanceador (null si está apagado)."
  value       = one(google_monitoring_uptime_check_config.lb[*].uptime_check_id)
}

output "dashboard_id" {
  description = "ID del dashboard base (null si no hay gráficos o está apagado)."
  value       = one(google_monitoring_dashboard.this[*].id)
}

output "armor_blocks_metric" {
  description = "Nombre de la métrica basada en logs de los bloqueos de Cloud Armor (null si está apagada)."
  value       = one(google_logging_metric.armor_blocks[*].name)
}

output "asset_feed_topic" {
  description = "Tema de Pub/Sub del feed de Cloud Asset Inventory (null si está apagado)."
  value       = one(google_pubsub_topic.asset_feed[*].id)
}

output "scc_topic" {
  description = "Tema de Pub/Sub de las notificaciones de SCC (null si está apagado)."
  value       = one(google_pubsub_topic.scc[*].id)
}

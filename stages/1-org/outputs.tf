output "folder_ids" {
  description = "IDs de las carpetas (folders/<id>) por nombre: common, dev, qa, prod."
  value       = { for name, f in google_folder.this : name => f.name }
}

output "project_ids" {
  description = "IDs de proyecto por clave (con project_layout = single todas apuntan a banorte-common-lab): common_net_hub, common_logging, common_security, common_backup, dev_net_spoke, qa_net_spoke, prod_net_spoke."
  value       = { for k, target in local.project_key : k => module.projects[target].project_id }
}

output "project_numbers" {
  description = "Números de proyecto por clave."
  value       = { for k, target in local.project_key : k => module.projects[target].project_number }
}

output "tag_key_id" {
  description = "ID de la llave de etiqueta de firewall (tagKeys/<número>)."
  value       = module.firewall_tags.tag_key_id
}

output "tag_key_namespaced_name" {
  description = "Nombre con espacio de nombres de la llave de etiqueta de firewall."
  value       = module.firewall_tags.tag_key_namespaced_name
}

output "tag_value_ids" {
  description = "IDs de los valores de etiqueta (tagValues/<número>): web, app, db, admin."
  value       = module.firewall_tags.tag_value_ids
}

output "log_bucket" {
  description = "Bucket de logs de auditoría: projects/<p>/locations/<l>/buckets/<b>."
  value       = module.log_export.bucket_name
}

output "log_sink_name" {
  description = "Nombre del sink de auditoría de la organización."
  value       = module.log_export.sink_name
}

output "project_layout" {
  description = "Disposición de proyectos aplicada: single o full."
  value       = var.project_layout
}

output "shared_vpc_host_project_ids" {
  description = "Proyecto host de Shared VPC de cada entorno (dev, qa, prod). Con project_layout = single los tres son banorte-common-lab."
  value       = { for e in ["dev", "qa", "prod"] : e => module.projects[local.project_key["${e}_net_spoke"]].project_id }
}

output "alert_policy_ids" {
  description = "IDs de las políticas de alerta de la organización, por nombre corto (vpn-down)."
  value       = module.observability.alert_policy_ids
}

output "asset_feed_topic" {
  description = "Tema de Pub/Sub del feed de cambios de recursos (null si enable_asset_feed = false)."
  value       = module.observability.asset_feed_topic
}

output "scc_topic" {
  description = "Tema de Pub/Sub de los hallazgos de SCC (null si enable_scc_notification = false)."
  value       = module.observability.scc_topic
}

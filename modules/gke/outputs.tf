output "cluster_id" {
  description = "ID del clúster."
  value       = google_container_cluster.this.id
}

output "cluster_name" {
  description = "Nombre del clúster."
  value       = google_container_cluster.this.name
}

output "location" {
  description = "Región o zona del clúster."
  value       = google_container_cluster.this.location
}

output "endpoint" {
  description = "Endpoint del plano de control."
  value       = google_container_cluster.this.endpoint
  sensitive   = true
}

output "ca_certificate" {
  description = "Certificado de la CA del clúster (base64)."
  value       = google_container_cluster.this.master_auth[0].cluster_ca_certificate
  sensitive   = true
}

output "workload_pool" {
  description = "Pool de Workload Identity del clúster."
  value       = "${var.project_id}.svc.id.goog"
}

output "node_pool_name" {
  description = "Nombre del node pool."
  value       = google_container_node_pool.this.name
}

output "backup_plan_id" {
  description = "ID del plan de Backup for GKE, o null si enable_backup_plan = false."
  value       = try(google_gke_backup_backup_plan.this[0].id, null)
}

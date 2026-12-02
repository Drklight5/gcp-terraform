output "host_project_id" {
  description = "Proyecto de la VPC. Con enable_shared_vpc_host = false no es host de Shared VPC: es el proyecto donde vive la red."
  value       = local.project_id
}

output "network_self_link" {
  description = "Self-link de la VPC del entorno."
  value       = module.spoke.network_self_link
}

output "network_id" {
  description = "ID de la VPC del entorno (projects/<proyecto>/global/networks/<vpc>)."
  value       = module.spoke.network_id
}

output "subnets" {
  description = "Subredes por clave (app, gke y, si hay DR, dr): id, name, region y cidr."
  value       = module.spoke.subnets
}

output "gke_secondary_ranges" {
  description = "Nombres de los rangos secundarios de la subred GKE para pods y servicios."
  value       = module.spoke.gke_secondary_ranges
}

output "network_policy_id" {
  description = "ID de la política de firewall de red asociada a la VPC."
  value       = module.firewall.network_policy_id
}

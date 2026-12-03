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

output "dr_gke_secondary_ranges" {
  description = "Rangos secundarios de la subred DR para el clúster GKE de respaldo (null si no hay)."
  value       = module.spoke.dr_gke_secondary_ranges
}

output "network_policy_id" {
  description = "ID de la política de firewall de red asociada a la VPC."
  value       = module.firewall.network_policy_id
}

output "cloud_ids_endpoint_id" {
  description = "ID del endpoint de Cloud IDS; null con enable_cloud_ids = false."
  value       = module.cloud_ids.endpoint_id
}

output "test_vm_name" {
  description = "Nombre de la VM de prueba; null con enable_test_vm = false."
  value       = one(google_compute_instance.test[*].name)
}

output "test_vm_zone" {
  description = "Zona de la VM de prueba; null con enable_test_vm = false."
  value       = one(google_compute_instance.test[*].zone)
}

output "connectivity_tests" {
  description = "Pruebas de conectividad: nombre en GCP y resultado esperado. El paso connectivity de apply.yml compara este resultado con el que devuelve la API."
  value = {
    for k, name in module.connectivity_tests.test_names : k => {
      name            = name
      expected_result = module.connectivity_tests.expected_results[k]
    }
  }
}

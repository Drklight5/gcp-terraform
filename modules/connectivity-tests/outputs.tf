output "test_ids" {
  description = "IDs de las pruebas de conectividad, por nombre."
  value       = { for name, t in google_network_management_connectivity_test.this : name => t.id }
}

output "test_names" {
  description = "Nombres completos de las pruebas (para gcloud network-management connectivity-tests describe), por nombre."
  value       = { for name, t in google_network_management_connectivity_test.this : name => t.name }
}

output "expected_results" {
  description = "Resultado esperado de cada prueba, por nombre. Terraform no lo verifica: compáralo con el resultado de la API."
  value       = { for name, t in var.connectivity_tests : name => t.expected_result }
}

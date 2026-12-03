output "project_id" {
  description = "ID del proyecto efímero."
  value       = module.project.project_id
  # Solo después de las APIs, la llave y los permisos del agente de servicio.
  depends_on = [module.project, module.kms]
}

output "kms_key_id" {
  description = "ID de la llave KMS del proyecto efímero."
  value       = module.kms.crypto_key_id
}

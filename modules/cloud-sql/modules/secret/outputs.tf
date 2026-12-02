output "secret_data" {
  description = "Valor del secreto. Efímero y sensible: solo para atributos de solo escritura."
  value       = ephemeral.google_secret_manager_secret_version.this.secret_data
  ephemeral   = true
  sensitive   = true
}

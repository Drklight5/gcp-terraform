output "name" {
  description = "Nombre de la instancia; null con enable_filestore = false."
  value       = try(google_filestore_instance.this[0].name, null)
}

output "ip_addresses" {
  description = "IPs privadas de la instancia; lista vacía con enable_filestore = false."
  value       = try(google_filestore_instance.this[0].networks[0].ip_addresses, [])
}

output "file_share_name" {
  description = "Nombre del recurso compartido NFS (se monta como <ip>:/<file_share_name>); null con enable_filestore = false."
  value       = try(google_filestore_instance.this[0].file_shares[0].name, null)
}

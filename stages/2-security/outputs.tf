output "key_ring_ids" {
  description = "IDs de los key rings por región."
  value       = { for region, kr in google_kms_key_ring.this : region => kr.id }
}

output "kms_key_ids" {
  description = "IDs de las llaves por región y servicio (sql, storage, filestore, pd, gke, secrets)."
  value = {
    for region in keys(local.regions) : region => {
      for name in local.key_names : name => google_kms_crypto_key.this["${region}/${name}"].id
    }
  }
}

output "secret_ids" {
  description = "ID completo de cada secreto base (projects/<p>/secrets/<id>), por nombre corto."
  value       = module.secrets.secret_ids
}

output "secret_names" {
  description = "ID corto de cada secreto base, por nombre corto."
  value       = module.secrets.secret_names
}

output "access_policy_id" {
  description = "ID numérico de la política de acceso de la organización."
  value       = google_access_context_manager_access_policy.this.name
}

output "perimeter_prod_id" {
  description = "ID del perímetro de prod (accessPolicies/<id>/servicePerimeters/<nombre>)."
  value       = module.perimeter_prod.perimeter_id
}

output "perimeter_prod_mode" {
  description = "dry_run o enforced."
  value       = module.perimeter_prod.mode
}

output "backup_vault_id" {
  description = "ID de la bóveda de respaldos."
  value       = module.backup_dr.backup_vault_id
}

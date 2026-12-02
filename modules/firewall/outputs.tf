output "tag_key_id" {
  description = "ID de la llave de etiqueta (tagKeys/<número>); null si se usan existing_tag_value_ids."
  value       = one(google_tags_tag_key.this[*].id)
}

output "tag_key_namespaced_name" {
  description = "Nombre con espacio de nombres de la llave (<padre>/<nombre>); null si se usan existing_tag_value_ids."
  value       = one(google_tags_tag_key.this[*].namespaced_name)
}

output "tag_value_ids" {
  description = "IDs de los valores (tagValues/<número>), por nombre corto: los creados o los de existing_tag_value_ids."
  value       = local.tag_value_ids
}

output "tag_value_namespaced_names" {
  description = "Nombres con espacio de nombres de los valores (<padre>/<llave>/<valor>), por nombre corto; vacío si se usan existing_tag_value_ids."
  value       = { for name, v in google_tags_tag_value.this : name => v.namespaced_name }
}

output "hierarchical_policy_id" {
  description = "ID de la política jerárquica (organizations/<número>/firewallPolicies/<id>); null si enable_hierarchical_policy = false."
  value       = one(google_compute_firewall_policy.hierarchical[*].id)
}

output "network_policy_id" {
  description = "ID de la política de red de la VPC; null si enable_network_policy = false."
  value       = one(google_compute_network_firewall_policy.this[*].id)
}

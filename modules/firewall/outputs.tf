output "tag_key_id" {
  description = "ID de la llave de etiqueta (tagKeys/<número>)."
  value       = google_tags_tag_key.this.id
}

output "tag_key_namespaced_name" {
  description = "Nombre con espacio de nombres de la llave (<padre>/<nombre>)."
  value       = google_tags_tag_key.this.namespaced_name
}

output "tag_value_ids" {
  description = "IDs de los valores (tagValues/<número>), por nombre corto."
  value       = { for name, v in google_tags_tag_value.this : name => v.id }
}

output "tag_value_namespaced_names" {
  description = "Nombres con espacio de nombres de los valores (<padre>/<llave>/<valor>), por nombre corto."
  value       = { for name, v in google_tags_tag_value.this : name => v.namespaced_name }
}

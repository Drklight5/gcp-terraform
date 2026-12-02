output "network_self_link" {
  description = "Self-link de la VPC hub."
  value       = google_compute_network.hub.self_link
}

output "network_id" {
  description = "ID de la VPC hub."
  value       = google_compute_network.hub.id
}

output "ncc_hub_id" {
  description = "ID del hub NCC (vacío si connectivity_mode != 'ncc')."
  value       = var.connectivity_mode == "ncc" ? google_network_connectivity_hub.hub[0].id : ""
}

output "router_ids" {
  description = "Map de IDs de Cloud Router por región."
  value       = { for r, router in google_compute_router.hub : r => router.id }
}

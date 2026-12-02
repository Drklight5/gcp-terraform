output "env_zone_names" {
  description = "Nombre de la zona privada de cada entorno."
  value       = { for e, z in google_dns_managed_zone.env : e => z.name }
}

output "env_zone_dns_names" {
  description = "Dominio de la zona privada de cada entorno."
  value       = { for e, z in google_dns_managed_zone.env : e => z.dns_name }
}

output "forwarding_zone_name" {
  description = "Nombre de la zona de reenvío hacia el DNS on-premises."
  value       = google_dns_managed_zone.onprem_forwarding.name
}

output "googleapis_zone_name" {
  description = "Nombre de la zona privada de googleapis.com."
  value       = google_dns_managed_zone.googleapis.name
}

output "peering_zone_names" {
  description = "Nombre de las zonas de peering hacia el hub, por <entorno>/<dominio>."
  value       = { for k, z in google_dns_managed_zone.peering : k => z.name }
}

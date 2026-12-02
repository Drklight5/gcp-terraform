output "project_id" {
  description = "Proyecto del hub."
  value       = local.project_id
}

output "network_self_link" {
  description = "Self-link de la VPC hub (peer_network de los entornos con connectivity_mode = peering)."
  value       = module.hub.network_self_link
}

output "network_id" {
  description = "ID de la VPC hub."
  value       = module.hub.network_id
}

output "ncc_hub_id" {
  description = "ID del hub NCC; los entornos lo usan como hub_ncc_hub_id (vacío con connectivity_mode = peering)."
  value       = module.hub.ncc_hub_id
}

output "router_ids" {
  description = "IDs de los Cloud Routers del hub por región (primary, dr)."
  value       = module.hub.router_ids
}

output "vpn_gateway_self_link" {
  description = "Self-link del gateway HA VPN del hub; null con connect_onprem_sim = false."
  value       = one(module.hybrid[*].gateway_self_link)
}

output "vpn_gateway_ip_addresses" {
  description = "IPs públicas de las dos interfaces del gateway; vacío con connect_onprem_sim = false."
  value       = try(module.hybrid[0].gateway_ip_addresses, [])
}

output "tunnel_names" {
  description = "Nombres de los dos túneles; vacío con connect_onprem_sim = false."
  value       = try(module.hybrid[0].tunnel_names, [])
}

output "forwarding_zone_name" {
  description = "Zona de reenvío de corp.local; null con connect_onprem_sim = false."
  value       = one(module.dns[*].forwarding_zone_name)
}

output "hierarchical_policy_id" {
  description = "ID de la política de firewall jerárquica."
  value       = module.firewall.hierarchical_policy_id
}

output "advertised_ranges" {
  description = "Rangos que el Cloud Router anuncia al datacenter; vacío con connect_onprem_sim = false."
  value       = try(module.hybrid[0].advertised_ranges, [])
}

output "onprem_gateway" {
  description = "Gateway HA VPN del otro lado (onprem-sim); null con connect_onprem_sim = false."
  value       = var.connect_onprem_sim ? local.onprem_gateway : null
}

output "onprem_dns_ip" {
  description = "IP del DNS on-premises a la que se reenvía corp.local; null con connect_onprem_sim = false."
  value       = var.connect_onprem_sim ? local.onprem_dns_ip : null
}

output "env_zone_names" {
  description = "Zona privada de cada entorno de dns_envs."
  value       = try(module.dns[0].env_zone_names, {})
}

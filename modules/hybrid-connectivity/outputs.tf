output "gateway_id" {
  description = "ID del gateway HA VPN."
  value       = google_compute_ha_vpn_gateway.this.id
}

output "gateway_self_link" {
  description = "Self-link del gateway HA VPN (peer_gcp_gateway del otro lado si es de GCP)."
  value       = google_compute_ha_vpn_gateway.this.self_link
}

output "gateway_ip_addresses" {
  description = "IPs públicas de las dos interfaces del gateway, para configurar el datacenter."
  value       = [for i in google_compute_ha_vpn_gateway.this.vpn_interfaces : i.ip_address]
}

output "tunnel_names" {
  description = "Nombres de los dos túneles."
  value       = [for k in sort(keys(google_compute_vpn_tunnel.this)) : google_compute_vpn_tunnel.this[k].name]
}

output "bgp_sessions" {
  description = "IPs BGP de cada sesión: la de Cloud Router y la del datacenter."
  value = {
    for k, p in google_compute_router_peer.this : p.name => {
      router_ip = split("/", google_compute_router_interface.this[k].ip_range)[0]
      peer_ip   = p.peer_ip_address
    }
  }
}

output "advertised_ranges" {
  description = "Rangos que Cloud Router anuncia al datacenter."
  value       = sort(keys(local.advertised_ranges))
}

output "ncc_spoke_id" {
  description = "ID del radio híbrido de NCC (vacío si connectivity_mode != 'ncc')."
  value       = var.connectivity_mode == "ncc" ? google_network_connectivity_spoke.hybrid[0].id : ""
}

output "ncc_spoke_group" {
  description = "Grupo de la topología STAR del radio híbrido (vacío si connectivity_mode != 'ncc')."
  value       = var.connectivity_mode == "ncc" ? google_network_connectivity_spoke.hybrid[0].group : ""
}

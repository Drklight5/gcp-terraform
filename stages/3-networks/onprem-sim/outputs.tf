output "network_self_link" {
  description = "Self-link de la VPC del datacenter simulado."
  value       = google_compute_network.onprem.self_link
}

output "vpn_gateway_self_link" {
  description = "Self-link del gateway HA VPN; va en peer_gcp_gateway de hybrid-connectivity en el hub."
  value       = google_compute_ha_vpn_gateway.onprem.self_link
}

output "vpn_gateway_ip_addresses" {
  description = "IPs públicas de las dos interfaces del gateway HA VPN."
  value       = [for i in google_compute_ha_vpn_gateway.onprem.vpn_interfaces : i.ip_address]
}

output "vm_name" {
  description = "Nombre de la VM de pruebas."
  value       = google_compute_instance.ping.name
}

output "vm_internal_ip" {
  description = "IP interna de la VM; el destino del ping desde el hub."
  value       = google_compute_instance.ping.network_interface[0].network_ip
}

output "dns_zone_name" {
  description = "Zona privada de corp.local."
  value       = google_dns_managed_zone.corp.name
}

output "tunnel_names" {
  description = "Nombres de los túneles (vacío mientras create_tunnels = false)."
  value       = [for k in sort(keys(google_compute_vpn_tunnel.onprem)) : google_compute_vpn_tunnel.onprem[k].name]
}

output "dns_inbound_forwarder_ip" {
  description = "IP del reenvío entrante de DNS: el DNS on-premises del demo. Va en onprem_dns_ip del módulo dns (null si Cloud DNS aún no la asigna)."
  value       = try(local.dns_forwarder_ips[0], null)
}

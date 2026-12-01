package main

# access_config asigna IPv4 pública; ipv6_access_config, IPv6 externa.
public_ip_blocks := {"access_config", "ipv6_access_config"}

deny contains msg if {
	some rc in vms
	some nic in rc.change.after.network_interface
	some block in public_ip_blocks
	count(nic[block]) > 0
	msg := sprintf("[public-ip] %s: %s asigna una IP pública.", [rc.address, block])
}

deny contains msg if {
	some rc in vms
	some i, _ in rc.change.after.network_interface
	some block in public_ip_blocks
	unknown(rc, ["network_interface", i, block])
	msg := sprintf("[public-ip] %s: %s se conoce hasta el apply; no se puede descartar una IP pública.", [rc.address, block])
}

# Interfaces enteras desconocidas (p. ej. heredadas de una plantilla).
deny contains msg if {
	some rc in vms
	unknown_interfaces(rc)
	msg := sprintf("[public-ip] %s: network_interface se conoce hasta el apply; decláralo sin access_config.", [rc.address])
}

unknown_interfaces(rc) if unknown(rc, ["network_interface"])

unknown_interfaces(rc) if {
	some element in rc.change.after_unknown.network_interface
	element == true
}

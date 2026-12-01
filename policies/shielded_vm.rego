package main

shielded(rc) if {
	some config in rc.change.after.shielded_instance_config
	config.enable_secure_boot == true
	config.enable_vtpm == true
	config.enable_integrity_monitoring == true
}

# VM y plantillas declaran Shielded VM completo. Heredarlo de una plantilla o
# imagen no basta: el plan no permite comprobarlo.
deny contains msg if {
	some rc in vms
	not shielded(rc)
	msg := sprintf(
		"[shielded-vm] %s: requiere shielded_instance_config con enable_secure_boot, enable_vtpm y enable_integrity_monitoring en true.",
		[rc.address],
	)
}

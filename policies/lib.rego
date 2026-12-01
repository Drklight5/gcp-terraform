# Utilidades comunes para evaluar `terraform show -json <plan>`.
package main

# Recursos administrados que existirán tras el apply. Omite borrados y data sources.
resources contains rc if {
	some rc in input.resource_changes
	rc.mode == "managed"
	is_object(rc.change.after)
}

# true si el valor en `path` solo se conocerá en el apply.
unknown(rc, path) if object.get(rc.change, array.concat(["after_unknown"], path), false) == true

# Instancias y plantillas de Compute Engine.
vm_types := {
	"google_compute_instance",
	"google_compute_instance_from_machine_image",
	"google_compute_instance_from_template",
	"google_compute_instance_template",
	"google_compute_region_instance_template",
}

vms contains rc if {
	some rc in resources
	rc.type in vm_types
}

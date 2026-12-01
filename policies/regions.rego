package main

allowed_regions := {"us-central1", "us-east4"}

# Atributos cuyo valor es una región, zona o ubicación.
location_keys := {
	"allowed_persistence_regions",
	"alternative_location_id",
	"auto_provisioning_locations",
	"data_locations",
	"distribution_policy_zones",
	"location",
	"location_id",
	"node_locations",
	"preferred_zone",
	"region",
	"replica_locations",
	"replica_zones",
	"secondary_location",
	"secondary_zone",
	"storage_location",
	"storage_locations",
	"zone",
	"zones",
}

# Subárboles de datos libres donde esas claves significan otra cosa.
free_form_keys := {
	"annotations",
	"effective_annotations",
	"effective_labels",
	"expr",
	"filter",
	"labels",
	"metadata",
	"resource_labels",
	"terraform_labels",
	"user_labels",
}

# "us-east4", "us-east4-a" y ".../regions/us-east4" se normalizan a la región.
region_of(value) := regex.replace(name, `^([a-z]+-[a-z]+[0-9]+)-[a-z]$`, "$1") if {
	parts := split(lower(value), "/")
	name := parts[count(parts) - 1]
}

# "global" no es una región.
allowed_location(value) if region_of(value) in (allowed_regions | {"global"})

# Dual-región personalizada: location es la multirregión contenedora y
# data_locations (que sí se evalúa) fija las regiones.
custom_dual_region(rc, path) if {
	rc.type == "google_storage_bucket"
	path == ["location"]
	count(rc.change.after.custom_placement_config[_].data_locations) > 0
}

location_values(rc) := {[key, value] |
	walk(rc.change.after, [path, value])
	is_string(value)
	value != ""
	names := [segment | some segment in path; is_string(segment)]
	count(names) > 0
	key := names[count(names) - 1]
	key in location_keys
	count({segment | some segment in names; segment in free_form_keys}) == 0
	not custom_dual_region(rc, path)
}

deny contains msg if {
	some rc in resources
	startswith(rc.type, "google_")
	some pair in location_values(rc)
	[key, value] := pair
	not allowed_location(value)
	msg := sprintf("[region] %s: %s = \"%s\" no está permitida (solo us-central1 y us-east4).", [rc.address, key, value])
}

# La replicación automática guarda el secreto en cualquier región.
deny contains msg if {
	some rc in resources
	rc.type == "google_secret_manager_secret"
	count(rc.change.after.replication[_].auto) > 0
	msg := sprintf("[region] %s: usa replication.user_managed en us-central1 o us-east4, no auto.", [rc.address])
}

# Región y zona de los bloques provider del módulo raíz.
provider_location(expression) := expression.constant_value

provider_location(expression) := input.variables[name].value if {
	some reference in expression.references
	startswith(reference, "var.")
	name := trim_prefix(reference, "var.")
}

deny contains msg if {
	some alias, provider in input.configuration.provider_config
	provider.name in {"google", "google-beta"}
	some key in {"region", "zone"}
	value := provider_location(provider.expressions[key])
	is_string(value)
	not allowed_location(value)
	msg := sprintf("[region] provider %s: %s = \"%s\" no está permitida.", [alias, key, value])
}

warn contains msg if {
	some rc in resources
	startswith(rc.type, "google_")
	some key in {"location", "region", "zone"}
	unknown(rc, [key])
	msg := sprintf("[region] %s: %s se conoce hasta el apply; revísala a mano.", [rc.address, key])
}

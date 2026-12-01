package main

# Plan mínimo con un solo recurso.
plan(type, after) := plan_unknown(type, after, {})

plan_unknown(type, after, after_unknown) := {"resource_changes": [{
	"address": sprintf("%s.t", [type]),
	"mode": "managed",
	"type": type,
	"name": "t",
	"change": {"actions": ["create"], "after": after, "after_unknown": after_unknown},
}]}

# Mensajes de `deny` de una regla concreta.
denials(rule, input_plan) := {msg |
	some msg in deny with input as input_plan
	startswith(msg, sprintf("[%s]", [rule]))
}

ok_labels := {
	"env": "dev",
	"app": "demo",
	"owner": "equipo-plataforma",
	"cost_center": "0000",
	"managed_by": "terraform",
}

test_borrados_no_se_evaluan if {
	p := {"resource_changes": [{
		"address": "google_storage_bucket.t",
		"mode": "managed",
		"type": "google_storage_bucket",
		"change": {"actions": ["delete"], "after": null, "after_unknown": {}},
	}]}
	count(deny) == 0 with input as p
}

test_data_sources_no_se_evaluan if {
	p := {"resource_changes": [{
		"address": "data.google_storage_bucket.t",
		"mode": "data",
		"type": "google_storage_bucket",
		"change": {"actions": ["read"], "after": {"location": "EU"}, "after_unknown": {}},
	}]}
	count(deny) == 0 with input as p
}

test_recursos_sin_cambios_si_se_evaluan if {
	p := {"resource_changes": [{
		"address": "google_storage_bucket.t",
		"mode": "managed",
		"type": "google_storage_bucket",
		"change": {"actions": ["no-op"], "after": {"labels": ok_labels}, "after_unknown": {}},
	}]}
	count(denials("bucket-public-access", p)) == 1
}

test_ejemplo_viola_cada_regla if {
	p := parse_config_file("examples/plan_violaciones.json")
	count(denials("bucket-public-access", p)) == 1
	count(denials("shielded-vm", p)) == 2
	count(denials("public-ip", p)) == 1
	count(denials("labels", p)) == 1
	count(denials("region", p)) == 1
}

test_ejemplo_conforme_pasa if {
	p := parse_config_file("examples/plan_conforme.json")
	count(p.resource_changes) > 0
	count(deny) == 0 with input as p
	count(warn) == 0 with input as p
}

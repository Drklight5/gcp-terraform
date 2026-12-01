package main

# Todo bucket bloquea el acceso público. Ausente o desconocido se rechaza.
deny contains msg if {
	some rc in resources
	rc.type == "google_storage_bucket"
	object.get(rc.change.after, "public_access_prevention", null) != "enforced"
	msg := sprintf("[bucket-public-access] %s: public_access_prevention debe ser \"enforced\".", [rc.address])
}

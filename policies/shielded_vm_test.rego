package main

full_shield := [{"enable_secure_boot": true, "enable_vtpm": true, "enable_integrity_monitoring": true}]

test_shielded_completo_pasa if {
	every type in vm_types {
		count(denials("shielded-vm", plan(type, {"shielded_instance_config": full_shield}))) == 0
	}
}

test_sin_shielded_se_rechaza if {
	every type in vm_types {
		count(denials("shielded-vm", plan(type, {"shielded_instance_config": []}))) == 1
	}
}

test_shielded_incompleto_se_rechaza if {
	every flag in ["enable_secure_boot", "enable_vtpm", "enable_integrity_monitoring"] {
		config := object.union(full_shield[0], {flag: false})
		p := plan("google_compute_instance", {"shielded_instance_config": [config]})
		count(denials("shielded-vm", p)) == 1
	}
}

test_shielded_heredado_de_plantilla_se_rechaza if {
	p := plan_unknown("google_compute_instance_from_template", {}, {"shielded_instance_config": true})
	count(denials("shielded-vm", p)) == 1
}

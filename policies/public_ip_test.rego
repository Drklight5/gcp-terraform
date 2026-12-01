package main

private_nic := {"access_config": [], "ipv6_access_config": []}

test_sin_ip_publica_pasa if {
	p := plan_unknown(
		"google_compute_instance",
		{"network_interface": [private_nic]},
		{"network_interface": [{"access_config": [], "ipv6_access_config": [], "network_ip": true}]},
	)
	count(denials("public-ip", p)) == 0
}

test_access_config_vacio_se_rechaza if {
	every type in vm_types {
		p := plan(type, {"network_interface": [{"access_config": [{}]}]})
		count(denials("public-ip", p)) == 1
	}
}

test_ipv6_externa_se_rechaza if {
	p := plan("google_compute_instance_template", {"network_interface": [{"ipv6_access_config": [{}]}]})
	count(denials("public-ip", p)) == 1
}

test_segunda_interfaz_publica_se_rechaza if {
	nics := [private_nic, {"access_config": [{}]}]
	count(denials("public-ip", plan("google_compute_instance", {"network_interface": nics}))) == 1
}

test_access_config_desconocido_se_rechaza if {
	p := plan_unknown(
		"google_compute_instance",
		{"network_interface": [{}]},
		{"network_interface": [{"access_config": true}]},
	)
	count(denials("public-ip", p)) == 1
}

test_interfaces_desconocidas_se_rechazan if {
	p := plan_unknown("google_compute_instance_from_template", {}, {"network_interface": true})
	count(denials("public-ip", p)) == 1
}

test_elemento_desconocido_se_rechaza if {
	p := plan_unknown("google_compute_instance", {"network_interface": [null]}, {"network_interface": [true]})
	count(denials("public-ip", p)) == 1
}

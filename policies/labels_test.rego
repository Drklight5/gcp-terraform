package main

test_etiquetas_completas_pasan if {
	p := plan("google_storage_bucket", {"labels": ok_labels})
	count(denials("labels", p)) == 0
}

test_cada_etiqueta_es_obligatoria if {
	every name in required_labels {
		p := plan("google_storage_bucket", {"labels": object.remove(ok_labels, [name])})
		count(denials("labels", p)) == 1
	}
}

test_etiqueta_vacia_cuenta_como_ausente if {
	p := plan("google_storage_bucket", {"labels": object.union(ok_labels, {"owner": ""})})
	count(denials("labels", p)) == 1
}

test_sin_labels_se_rechaza if {
	count(denials("labels", plan("google_compute_instance", {}))) == 1
}

test_managed_by_debe_ser_terraform if {
	p := plan("google_storage_bucket", {"labels": object.union(ok_labels, {"managed_by": "consola"})})
	count(denials("labels", p)) == 1
}

test_default_labels_del_proveedor_cuentan if {
	p := plan("google_compute_address", {"terraform_labels": ok_labels})
	count(denials("labels", p)) == 0
}

test_valor_desconocido_cuenta_como_presente if {
	p := plan_unknown(
		"google_storage_bucket",
		{"labels": object.remove(ok_labels, ["app"])},
		{"labels": {"app": true}},
	)
	count(denials("labels", p)) == 0
}

test_mapa_desconocido_se_rechaza if {
	p := plan_unknown("google_storage_bucket", {}, {"labels": true})
	count(denials("labels", p)) == 1
}

test_tipo_exento_pasa if {
	count(denials("labels", plan("google_compute_network", {}))) == 0
}

test_iam_exento if {
	count(denials("labels", plan("google_project_iam_member", {}))) == 0
	count(denials("labels", plan("google_kms_crypto_key_iam_binding", {}))) == 0
	count(denials("labels", plan("google_project_iam_audit_config", {}))) == 0
}

test_otros_proveedores_no_aplican if {
	count(denials("labels", plan("terraform_data", {}))) == 0
}

test_cloud_sql_usa_user_labels if {
	ok := plan("google_sql_database_instance", {"settings": [{"user_labels": ok_labels}]})
	count(denials("labels", ok)) == 0
	count(denials("labels", plan("google_sql_database_instance", {"settings": [{}]}))) == 1
}

test_gke_usa_resource_labels if {
	cluster := plan("google_container_cluster", {"resource_labels": ok_labels})
	count(denials("labels", cluster)) == 0
	pool := plan("google_container_node_pool", {"node_config": [{"resource_labels": ok_labels}]})
	count(denials("labels", pool)) == 0
	k8s_only := plan("google_container_node_pool", {"node_config": [{"labels": ok_labels}]})
	count(denials("labels", k8s_only)) == 1
}

test_canal_de_monitoreo_usa_user_labels if {
	ok := plan("google_monitoring_notification_channel", {"user_labels": ok_labels})
	count(denials("labels", ok)) == 0
	config_only := plan("google_monitoring_notification_channel", {"labels": ok_labels})
	count(denials("labels", config_only)) == 1
}

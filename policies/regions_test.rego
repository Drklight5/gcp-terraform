package main

test_regiones_permitidas_pasan if {
	every value in [
		"us-central1",
		"us-east4",
		"US-CENTRAL1",
		"us-east4-c",
		"global",
		"https://www.googleapis.com/compute/v1/projects/p/regions/us-central1",
		"projects/p/zones/us-central1-a",
	] {
		count(denials("region", plan("google_compute_address", {"region": value}))) == 0
	}
}

test_otras_ubicaciones_se_rechazan if {
	every value in ["us-east1", "europe-west1-b", "US", "EU", "NAM4", "us"] {
		count(denials("region", plan("google_storage_bucket", {"location": value}))) == 1
	}
}

test_ubicaciones_anidadas_se_evaluan if {
	after := {"replication": [{"user_managed": [{"replicas": [{"location": "europe-west1"}]}]}]}
	count(denials("region", plan("google_secret_manager_secret", after))) == 1
}

test_listas_de_zonas_se_evaluan if {
	after := {"node_locations": ["us-central1-a", "europe-west1-b"]}
	count(denials("region", plan("google_container_node_pool", after))) == 1
}

test_replicacion_automatica_se_rechaza if {
	after := {"replication": [{"auto": [{}], "user_managed": []}]}
	count(denials("region", plan("google_secret_manager_secret", after))) == 1
}

test_dual_region_permitida if {
	after := {"location": "US", "custom_placement_config": [{"data_locations": ["US-CENTRAL1", "US-EAST4"]}]}
	count(denials("region", plan("google_storage_bucket", after))) == 0
}

test_dual_region_ajena_se_rechaza if {
	after := {"location": "US", "custom_placement_config": [{"data_locations": ["US-CENTRAL1", "US-WEST1"]}]}
	count(denials("region", plan("google_storage_bucket", after))) == 1
}

test_etiquetas_y_metadata_no_son_ubicaciones if {
	after := {
		"labels": {"region": "norte"},
		"metadata": {"zone": "dmz", "location": "mx"},
		"zone": "us-central1-a",
	}
	count(denials("region", plan("google_compute_instance", after))) == 0
}

provider_plan(expression, variables) := {
	"resource_changes": [],
	"variables": variables,
	"configuration": {"provider_config": {"google": {"name": "google", "expressions": {"region": expression}}}},
}

test_provider_con_constante_ajena_se_rechaza if {
	count(denials("region", provider_plan({"constant_value": "europe-west1"}, {}))) == 1
}

test_provider_con_variable_ajena_se_rechaza if {
	p := provider_plan({"references": ["var.region"]}, {"region": {"value": "us-west1"}})
	count(denials("region", p)) == 1
}

test_provider_permitido_pasa if {
	p := provider_plan({"references": ["var.region"]}, {"region": {"value": "us-east4"}})
	count(denials("region", p)) == 0
}

test_ubicacion_desconocida_solo_advierte if {
	p := plan_unknown("google_compute_address", {}, {"region": true})
	count(denials("region", p)) == 0
	count(warn) == 1 with input as p
}

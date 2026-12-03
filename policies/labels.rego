package main

required_labels := {"env", "app", "owner", "cost_center", "managed_by"}

# Tipos google_* que no aceptan labels (proveedor 8.x). Un tipo que no esté aquí
# se evalúa: si no acepta labels, agrégalo a la lista.
exempt_types := {
	# Organización, proyectos e identidad
	"google_access_context_manager_access_level",
	"google_access_context_manager_access_policy",
	"google_access_context_manager_egress_policy",
	"google_access_context_manager_ingress_policy",
	"google_access_context_manager_service_perimeter",
	"google_access_context_manager_service_perimeter_resource",
	"google_access_context_manager_service_perimeters",
	"google_billing_budget", # budget_filter.labels filtra gasto; no etiqueta el presupuesto
	"google_billing_project_info",
	"google_cloud_asset_organization_feed", # Feed de Cloud Asset Inventory: el recurso no tiene labels
	"google_binary_authorization_policy", # Política singleton del proyecto; el recurso no tiene labels
	"google_backup_dr_backup_plan_association", # Asociación plan-recurso de Backup and DR; el recurso no tiene labels
	"google_essential_contacts_contact",
	"google_folder",
	"google_iam_deny_policy",
	"google_iam_workload_identity_pool",
	"google_iam_workload_identity_pool_provider",
	"google_org_policy_custom_constraint",
	"google_org_policy_policy",
	"google_organization_iam_custom_role",
	"google_organization_policy",
	"google_folder_organization_policy",
	"google_project_organization_policy",
	"google_project_default_service_accounts",
	"google_project_iam_custom_role",
	"google_project_service",
	"google_project_service_identity",
	"google_resource_manager_lien",
	"google_scc_v2_organization_notification_config", # Notificación de SCC: el recurso no tiene labels
	"google_service_account",
	"google_service_account_key",
	"google_service_networking_connection",
	"google_service_networking_peered_dns_domain",
	"google_service_networking_vpc_service_controls",
	"google_tags_location_tag_binding",
	"google_tags_tag_binding",
	"google_tags_tag_key",
	"google_tags_tag_value",
	# Redes
	"google_compute_firewall",
	"google_compute_firewall_policy",
	"google_compute_firewall_policy_association",
	"google_compute_firewall_policy_rule",
	"google_compute_network",
	"google_compute_network_attachment",
	"google_compute_network_firewall_policy",
	"google_compute_network_firewall_policy_association",
	"google_compute_network_firewall_policy_rule",
	"google_compute_network_peering",
	"google_compute_network_peering_routes_config",
	"google_compute_packet_mirroring",
	"google_compute_project_default_network_tier",
	"google_compute_region_network_firewall_policy",
	"google_compute_region_network_firewall_policy_association",
	"google_compute_region_network_firewall_policy_rule",
	"google_compute_route",
	"google_compute_router",
	"google_compute_router_interface",
	"google_compute_router_nat",
	"google_compute_router_peer",
	"google_compute_service_attachment",
	"google_compute_shared_vpc_host_project",
	"google_compute_shared_vpc_service_project",
	"google_compute_subnetwork",
	"google_compute_vpn_gateway",
	"google_dns_policy",
	"google_dns_record_set",
	"google_dns_response_policy",
	"google_dns_response_policy_rule",
	"google_vpc_access_connector",
	# Balanceo y seguridad perimetral
	"google_cloud_ids_endpoint",
	"google_compute_backend_bucket",
	"google_compute_backend_service",
	"google_compute_global_network_endpoint",
	"google_compute_global_network_endpoint_group",
	"google_compute_health_check",
	"google_compute_managed_ssl_certificate",
	"google_compute_network_endpoint",
	"google_compute_network_endpoint_group",
	"google_compute_region_backend_service",
	"google_compute_region_health_check",
	"google_compute_region_network_endpoint",
	"google_compute_region_network_endpoint_group",
	"google_compute_region_security_policy",
	"google_compute_region_security_policy_rule",
	"google_compute_region_ssl_certificate",
	"google_compute_region_ssl_policy",
	"google_compute_region_target_http_proxy",
	"google_compute_region_target_https_proxy",
	"google_compute_region_target_tcp_proxy",
	"google_compute_region_url_map",
	"google_compute_security_policy", # Cloud Armor: el recurso no tiene labels
	"google_compute_security_policy_rule",
	"google_compute_ssl_certificate",
	"google_compute_ssl_policy",
	"google_compute_target_grpc_proxy",
	"google_compute_target_http_proxy",
	"google_compute_target_https_proxy",
	"google_compute_target_ssl_proxy",
	"google_compute_target_tcp_proxy",
	"google_compute_url_map",
	# Cómputo
	"google_compute_attached_disk",
	"google_compute_autoscaler",
	"google_compute_disk_resource_policy_attachment",
	"google_compute_instance_group",
	"google_compute_instance_group_manager", # all_instances_config.labels es de las VM
	"google_compute_instance_group_membership",
	"google_compute_instance_group_named_port",
	"google_compute_per_instance_config",
	"google_compute_project_metadata",
	"google_compute_project_metadata_item",
	"google_compute_region_autoscaler",
	"google_compute_region_disk_resource_policy_attachment",
	"google_compute_region_instance_group_manager",
	"google_compute_region_per_instance_config",
	"google_compute_resource_policy",
	"google_compute_resource_policy_attachment",
	# Cifrado y secretos
	"google_kms_autokey_config",
	"google_kms_crypto_key_version",
	"google_kms_key_handle",
	"google_kms_key_ring",
	"google_kms_secret_ciphertext",
	"google_secret_manager_regional_secret_version",
	"google_secret_manager_secret_version",
	# Datos y almacenamiento
	"google_redis_cluster_user_created_connections",
	"google_sql_database",
	"google_sql_source_representation_instance",
	"google_sql_ssl_cert",
	"google_sql_user",
	"google_storage_bucket_access_control",
	"google_storage_bucket_acl",
	"google_storage_bucket_object",
	"google_storage_default_object_access_control",
	"google_storage_default_object_acl",
	"google_storage_hmac_key",
	"google_storage_managed_folder",
	"google_storage_notification",
	"google_storage_object_access_control",
	"google_storage_object_acl",
	"google_storage_transfer_job",
	# Observabilidad, respaldo y CI
	"google_backup_dr_backup_plan_association",
	"google_backup_dr_management_server",
	"google_backup_dr_service_config",
	"google_cloud_scheduler_job",
	"google_logging_folder_bucket_config",
	"google_logging_folder_exclusion",
	"google_logging_folder_settings",
	"google_logging_folder_sink",
	"google_logging_linked_dataset",
	"google_logging_log_view",
	"google_logging_metric",
	"google_logging_organization_bucket_config",
	"google_logging_organization_exclusion",
	"google_logging_organization_settings",
	"google_logging_organization_sink",
	"google_logging_project_bucket_config",
	"google_logging_project_exclusion",
	"google_logging_project_sink",
	"google_monitoring_dashboard",
	"google_monitoring_group",
	"google_monitoring_metric_descriptor",
	"google_monitoring_monitored_project",
}

# Los recursos IAM nunca aceptan labels.
iam_suffix := `_iam_(member|binding|policy|audit_config)$`

# Tipos que guardan las etiquetas en otro atributo.
label_paths := {
	"google_cloud_run_domain_mapping": [["metadata", "labels"], ["metadata", "terraform_labels"]],
	"google_cloud_run_service": [["metadata", "labels"], ["metadata", "terraform_labels"]],
	"google_container_cluster": [["resource_labels"], ["terraform_labels"]],
	"google_container_node_pool": [["node_config", "resource_labels"]],
	"google_monitoring_alert_policy": [["user_labels"]],
	"google_monitoring_custom_service": [["user_labels"]],
	"google_monitoring_notification_channel": [["user_labels"]], # labels configura el canal
	"google_monitoring_service": [["user_labels"]],
	"google_monitoring_slo": [["user_labels"]],
	"google_monitoring_uptime_check_config": [["user_labels"]],
	"google_sql_database_instance": [["settings", "user_labels"]],
}

# terraform_labels incluye las default_labels del proveedor.
default_label_paths := [["labels"], ["terraform_labels"]]

labeled_resources contains rc if {
	some rc in resources
	startswith(rc.type, "google_")
	not rc.type in exempt_types
	not regex.match(iam_suffix, rc.type)
}

# Valor en `path`, atravesando los bloques anidados (listas en el JSON).
values_at(obj, path) := {value |
	count(path) == 1
	value := obj[path[0]]
} | {value |
	count(path) == 2
	value := obj[path[0]][_][path[1]]
}

label_maps(rc) := {m |
	some path in object.get(label_paths, rc.type, default_label_paths)
	some m in values_at(rc.change.after, path)
	is_object(m)
}

has_label(rc, name) if {
	some m in label_maps(rc)
	m[name] != ""
}

# Clave presente con valor conocido hasta el apply.
has_label(rc, name) if {
	some path in object.get(label_paths, rc.type, default_label_paths)
	some m in values_at(rc.change.after_unknown, path)
	m[name] == true
}

# El mapa completo se conoce hasta el apply.
unknown_label_map(rc) if {
	some path in object.get(label_paths, rc.type, default_label_paths)
	true in values_at(rc.change.after_unknown, path)
}

unverifiable(rc) if {
	count(label_maps(rc)) == 0
	unknown_label_map(rc)
}

deny contains msg if {
	some rc in labeled_resources
	unverifiable(rc)
	msg := sprintf(
		"[labels] %s: etiquetas sin declarar o conocidas hasta el apply; no se pueden verificar.",
		[rc.address],
	)
}

deny contains msg if {
	some rc in labeled_resources
	not unverifiable(rc)
	missing := {name | some name in required_labels; not has_label(rc, name)}
	count(missing) > 0
	msg := sprintf("[labels] %s: faltan etiquetas: %s.", [rc.address, concat(", ", sort(missing))])
}

deny contains msg if {
	some rc in labeled_resources
	some m in label_maps(rc)
	value := m.managed_by
	value != ""
	value != "terraform"
	msg := sprintf("[labels] %s: managed_by debe ser \"terraform\".", [rc.address])
}

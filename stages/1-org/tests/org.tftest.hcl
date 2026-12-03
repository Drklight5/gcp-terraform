mock_provider "google" {
  mock_resource "google_folder" {
    defaults = {
      folder_id = "210987654321"
      name      = "folders/210987654321"
    }
  }

  mock_resource "google_logging_organization_sink" {
    defaults = {
      writer_identity = "serviceAccount:service-org-123456789012@gcp-sa-logging.iam.gserviceaccount.com"
    }
  }

  mock_resource "google_tags_tag_key" {
    defaults = {
      id = "tagKeys/111111111111"
    }
  }
}

mock_provider "google-beta" {}

# El estado remoto de 0-bootstrap no existe en las pruebas.
override_data {
  target = data.terraform_remote_state.bootstrap
  values = {
    outputs = {
      seed_project_id = "terraform-bnt"
      service_accounts = {
        security  = "sa-tf-security@terraform-bnt.iam.gserviceaccount.com"
        projects  = "sa-tf-projects@terraform-bnt.iam.gserviceaccount.com"
        workloads = "sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"
      }
    }
  }
}

# Los proveedores simulados no importan: se sustituyen las políticas importadas.
override_resource {
  target = google_org_policy_policy.enforced["iam.disableServiceAccountKeyCreation"]
}

override_resource {
  target = google_org_policy_policy.enforced["storage.uniformBucketLevelAccess"]
}

variables {
  org_id          = "123456789012"
  billing_account = "0A0A0A-0B0B0B-0C0C0C"
  state_bucket    = "banorte-bootstrap-seed-tfstate"

  iam_groups = {
    "grp-org-admins"      = { email = "org-admins@googlegroups.com" }
    "grp-network-admins"  = { email = "network-admins@googlegroups.com" }
    "grp-security-admins" = { email = "security-admins@googlegroups.com" }
    "grp-devs"            = { email = "devs@googlegroups.com" }
    "grp-auditores"       = { email = "auditores@googlegroups.com" }
    "grp-billing-admins"  = { email = "billing-admins@googlegroups.com" }
  }
}

run "carpetas_y_proyecto_unico" {
  command = apply

  assert {
    condition     = toset(keys(google_folder.this)) == toset(["common", "dev", "qa", "prod"])
    error_message = "Las carpetas deben ser common, dev, qa y prod."
  }

  assert {
    condition     = toset(keys(module.projects)) == toset(["common_lab"])
    error_message = "Por defecto (single) debe crearse un solo proyecto."
  }

  assert {
    condition     = length(output.project_ids) == 7 && alltrue([for k, id in output.project_ids : id == "banorte-common-lab"])
    error_message = "Las siete claves lógicas deben apuntar al proyecto único."
  }

  assert {
    condition     = output.log_bucket == "projects/banorte-common-lab/locations/us-central1/buckets/banorte-common-log-audit-logs"
    error_message = "El bucket de logs debe estar en el proyecto único."
  }

  assert {
    condition     = output.folder_ids["dev"] == "folders/210987654321" && length(output.project_numbers) == 7 && output.project_layout == "single"
    error_message = "Las salidas de carpetas y proyectos son incorrectas."
  }
}

run "proyecto_unico_con_todas_las_apis" {
  command = plan

  assert {
    condition = alltrue([
      for api in [
        "compute.googleapis.com", "dns.googleapis.com", "networkconnectivity.googleapis.com",
        "servicenetworking.googleapis.com", "networkmanagement.googleapis.com", "ids.googleapis.com",
        "cloudkms.googleapis.com", "secretmanager.googleapis.com", "securitycenter.googleapis.com",
        "backupdr.googleapis.com", "storage.googleapis.com", "logging.googleapis.com", "monitoring.googleapis.com",
      ] : contains(module.projects["common_lab"].enabled_apis, api)
    ])
    error_message = "El proyecto único debe habilitar las APIs de todos los proyectos."
  }
}

run "proyectos_modo_completo" {
  command = apply

  variables {
    project_layout = "full"
  }

  assert {
    condition = {
      for k, m in module.projects : k => m.project_id
      } == {
      common_net_hub  = "banorte-common-net-hub"
      common_logging  = "banorte-common-logging"
      common_security = "banorte-common-security"
      common_backup   = "banorte-common-backup"
      dev_net_spoke   = "banorte-dev-net-spoke"
      qa_net_spoke    = "banorte-qa-net-spoke"
      prod_net_spoke  = "banorte-prod-net-spoke"
    }
    error_message = "Los IDs de proyecto no siguen la convención pedida."
  }

  assert {
    condition     = alltrue([for k, m in module.projects : length(m.project_id) <= 30])
    error_message = "Un ID de proyecto excede 30 caracteres."
  }

  assert {
    condition     = output.log_bucket == "projects/banorte-common-logging/locations/us-central1/buckets/banorte-common-log-audit-logs"
    error_message = "El bucket de logs debe estar en el proyecto de logging."
  }

  assert {
    condition     = length(google_project_iam_member.devs_lab_project) == 0
    error_message = "En el modo completo los desarrolladores solo tienen roles en la carpeta dev."
  }
}

run "sufijo_de_proyectos" {
  command = plan

  variables {
    project_id_suffix = "a1b2"
  }

  assert {
    condition     = module.projects["common_lab"].project_id == "banorte-common-lab-a1b2"
    error_message = "El sufijo debe agregarse al ID del proyecto único."
  }
}

run "sufijo_en_modo_completo" {
  command = plan

  variables {
    project_layout    = "full"
    project_id_suffix = "a1b2"
  }

  assert {
    condition     = module.projects["common_security"].project_id == "banorte-common-security-a1b2" && length(module.projects["common_security"].project_id) <= 30
    error_message = "El sufijo debe agregarse al ID sin exceder 30 caracteres."
  }
}

run "politicas_por_defecto" {
  command = plan

  assert {
    condition = local.enforced_constraints == toset([
      "iam.disableServiceAccountKeyCreation",
      "storage.uniformBucketLevelAccess",
      "compute.managed.vmExternalIpAccess",
      "iam.managed.disableServiceAccountKeyCreation",
      "storage.publicAccessPrevention",
      "compute.requireShieldedVm",
    ])
    error_message = "Faltan políticas booleanas de organización."
  }

  assert {
    condition     = google_org_policy_policy.resource_locations[0].spec[0].rules[0].values[0].allowed_values == tolist(["in:us-central1-locations", "in:us-east4-locations"])
    error_message = "gcp.resourceLocations debe permitir solo us-central1 y us-east4."
  }

  assert {
    condition     = length(google_org_policy_policy.allowed_policy_members) == 0
    error_message = "La restricción de miembros debe estar apagada por defecto."
  }

  assert {
    condition     = alltrue([for k, p in google_org_policy_policy.enforced : p.parent == "organizations/123456789012" && p.name == "organizations/123456789012/policies/${k}"])
    error_message = "Las políticas deben crearse a nivel organización."
  }
}

run "politicas_apagables_pero_no_las_existentes" {
  command = plan

  variables {
    org_policies = {
      vm_external_ip_access    = false
      disable_sa_key_creation  = false
      resource_locations       = false
      public_access_prevention = false
      require_shielded_vm      = false
    }
  }

  assert {
    condition     = local.enforced_constraints == toset(["iam.disableServiceAccountKeyCreation", "storage.uniformBucketLevelAccess"])
    error_message = "Las políticas ya activas en la organización no se pueden apagar."
  }

  assert {
    condition     = length(google_org_policy_policy.resource_locations) == 0
    error_message = "resource_locations = false debe omitir la política."
  }
}

run "restriccion_de_miembros_managed" {
  command = plan

  variables {
    enable_domain_restriction  = true
    domain_restriction_members = ["user:admin@example.com"]
  }

  assert {
    condition     = google_org_policy_policy.allowed_policy_members[0].name == "organizations/123456789012/policies/iam.managed.allowedPolicyMembers"
    error_message = "Debe usarse la restricción managed."
  }

  assert {
    condition     = strcontains(google_org_policy_policy.allowed_policy_members[0].spec[0].rules[0].parameters, "//cloudresourcemanager.googleapis.com/organizations/123456789012")
    error_message = "Debe permitir el conjunto de principales de la organización."
  }

  assert {
    condition     = strcontains(google_org_policy_policy.allowed_policy_members[0].spec[0].rules[0].parameters, "user:admin@example.com") && strcontains(google_org_policy_policy.allowed_policy_members[0].spec[0].rules[0].parameters, "group:org-admins@googlegroups.com")
    error_message = "Debe permitir a iam_groups y a domain_restriction_members."
  }
}

run "sink_y_etiquetas" {
  command = apply

  assert {
    condition     = output.log_bucket == "projects/banorte-common-lab/locations/us-central1/buckets/banorte-common-log-audit-logs"
    error_message = "El bucket de logs debe estar en el proyecto de logging."
  }

  assert {
    condition     = output.log_sink_name == "banorte-common-log-audit-sink"
    error_message = "Nombre del sink incorrecto."
  }

  assert {
    condition     = toset(keys(output.tag_value_ids)) == toset(["web", "app", "db", "admin"]) && output.tag_key_id == "tagKeys/111111111111"
    error_message = "Las etiquetas seguras de firewall son incorrectas."
  }
}

run "roles_de_grupos" {
  command = plan

  assert {
    condition     = google_organization_iam_member.groups["grp-org-admins/roles/resourcemanager.organizationAdmin/0"].member == "group:org-admins@googlegroups.com"
    error_message = "grp-org-admins debe ser administrador de la organización."
  }

  assert {
    condition     = !anytrue([for k, b in google_organization_iam_member.groups : b.role == "roles/owner" || b.role == "roles/editor"])
    error_message = "No se permiten roles básicos a nivel organización."
  }

  assert {
    condition     = !anytrue([for k, _ in google_organization_iam_member.groups : strcontains(k, "@")]) && !anytrue([for k, _ in google_folder_iam_member.devs : strcontains(k, "@")])
    error_message = "Las claves de los recursos no deben contener correos."
  }

  assert {
    condition     = length(google_folder_iam_member.devs) == 5 && alltrue([for k, b in google_folder_iam_member.devs : startswith(k, "grp-devs/")])
    error_message = "grp-devs solo debe tener roles en la carpeta dev."
  }

  assert {
    condition     = length(google_project_iam_member.devs_lab_project) == 5
    error_message = "En el modo de proyecto único, grp-devs debe recibir sus roles también en ese proyecto."
  }

  assert {
    condition     = !anytrue([for k, _ in google_organization_iam_member.groups : startswith(k, "grp-devs/")])
    error_message = "grp-devs no debe tener roles en la organización."
  }

  assert {
    condition     = google_project_iam_member.auditors_log_view["0"].role == "roles/logging.viewAccessor" && strcontains(google_project_iam_member.auditors_log_view["0"].condition[0].expression, "/views/_AllLogs")
    error_message = "Los auditores deben leer solo la vista del bucket de auditoría."
  }
}

run "usuarios_en_lugar_de_grupo" {
  command = plan

  variables {
    iam_groups = {
      "grp-org-admins"      = { email = "org-admins@googlegroups.com" }
      "grp-network-admins"  = { email = "network-admins@googlegroups.com" }
      "grp-security-admins" = { email = "security-admins@googlegroups.com" }
      "grp-devs"            = { email = "devs@googlegroups.com" }
      "grp-auditores"       = { email = "auditores@googlegroups.com" }
      "grp-billing-admins"  = { email = "ignorado@googlegroups.com", users = ["ana@example.com", "luis@example.com"] }
    }
  }

  assert {
    condition     = google_organization_iam_member.groups["grp-billing-admins/roles/billing.viewer/0"].member == "user:ana@example.com" && google_organization_iam_member.groups["grp-billing-admins/roles/billing.viewer/1"].member == "user:luis@example.com"
    error_message = "Con users, los roles deben otorgarse a cada usuario."
  }
}

run "rechaza_grupos_incompletos" {
  command = plan

  variables {
    iam_groups = {
      "grp-org-admins" = { email = "org-admins@googlegroups.com" }
    }
  }

  expect_failures = [var.iam_groups]
}

run "rechaza_grupo_sin_correo" {
  command = plan

  variables {
    iam_groups = {
      "grp-org-admins"      = {}
      "grp-network-admins"  = { email = "network-admins@googlegroups.com" }
      "grp-security-admins" = { email = "security-admins@googlegroups.com" }
      "grp-devs"            = { email = "devs@googlegroups.com" }
      "grp-auditores"       = { email = "auditores@googlegroups.com" }
      "grp-billing-admins"  = { email = "billing-admins@googlegroups.com" }
    }
  }

  expect_failures = [var.iam_groups]
}

run "rechaza_org_id_invalido" {
  command = plan

  variables {
    org_id = "organizations/123456789012"
  }

  expect_failures = [var.org_id]
}

run "rechaza_sufijo_invalido" {
  command = plan

  variables {
    project_id_suffix = "Mayusculas-largas"
  }

  expect_failures = [var.project_id_suffix]
}

run "rechaza_etiquetas_incompletas" {
  command = plan

  variables {
    labels = { app = "landing-zone" }
  }

  expect_failures = [var.labels]
}

run "rechaza_retencion_invalida" {
  command = plan

  variables {
    log_retention_days = 0
  }

  expect_failures = [var.log_retention_days]
}

run "rechaza_disposicion_invalida" {
  command = plan

  variables {
    project_layout = "doble"
  }

  expect_failures = [var.project_layout]
}

run "permisos_de_sa_tf_security" {
  command = plan

  assert {
    condition     = google_project_iam_member.tf_security_backup.role == "roles/backupdr.admin" && google_project_iam_member.tf_security_backup.member == "serviceAccount:sa-tf-security@terraform-bnt.iam.gserviceaccount.com"
    error_message = "sa-tf-security debe administrar la bóveda de respaldos en el proyecto de respaldos."
  }

  assert {
    condition     = google_project_iam_member.tf_workloads_backup.role == "roles/backupdr.userv2" && google_project_iam_member.tf_workloads_backup.project == "banorte-common-lab" && google_project_iam_member.tf_workloads_backup.member == "serviceAccount:sa-tf-workloads@terraform-bnt.iam.gserviceaccount.com"
    error_message = "sa-tf-workloads debe poder crear y asociar planes en el proyecto de la bóveda de respaldos."
  }

  assert {
    condition     = google_project_iam_member.tf_security_identity.role == "roles/serviceusage.serviceUsageConsumer" && google_project_iam_member.tf_security_identity.project == "banorte-common-lab"
    error_message = "sa-tf-security debe poder crear agentes de servicio en el proyecto de seguridad."
  }
}

run "permisos_de_sa_tf_security_en_modo_completo" {
  command = plan

  variables {
    project_layout = "full"
  }

  assert {
    condition     = google_project_iam_member.tf_security_backup.project == "banorte-common-backup" && google_project_iam_member.tf_security_identity.project == "banorte-common-security"
    error_message = "En el modo completo los permisos van en sus proyectos propios."
  }
}

run "shared_vpc_host_en_modo_unico" {
  command = apply

  assert {
    condition     = toset(keys(google_compute_shared_vpc_host_project.this)) == toset(["common_lab"]) && google_compute_shared_vpc_host_project.this["common_lab"].project == "banorte-common-lab"
    error_message = "En single el host debe ser banorte-common-lab."
  }

  assert {
    condition     = toset(keys(output.shared_vpc_host_project_ids)) == toset(["dev", "qa", "prod"]) && alltrue([for e, id in output.shared_vpc_host_project_ids : id == "banorte-common-lab"])
    error_message = "shared_vpc_host_project_ids debe apuntar a banorte-common-lab en dev, qa y prod."
  }

  assert {
    condition     = contains(module.projects["common_lab"].enabled_apis, "container.googleapis.com")
    error_message = "El host necesita container.googleapis.com."
  }
}

run "shared_vpc_host_en_modo_completo" {
  command = apply

  variables {
    project_layout = "full"
  }

  assert {
    condition     = toset(keys(google_compute_shared_vpc_host_project.this)) == toset(["dev_net_spoke", "qa_net_spoke", "prod_net_spoke"])
    error_message = "En full los hosts deben ser los tres net-spoke."
  }

  assert {
    condition     = output.shared_vpc_host_project_ids == { dev = "banorte-dev-net-spoke", qa = "banorte-qa-net-spoke", prod = "banorte-prod-net-spoke" }
    error_message = "Cada entorno debe tener su net-spoke como host."
  }

  assert {
    condition = alltrue([
      for k in ["dev_net_spoke", "qa_net_spoke", "prod_net_spoke"] : contains(module.projects[k].enabled_apis, "container.googleapis.com")
    ]) && !contains(module.projects["common_net_hub"].enabled_apis, "container.googleapis.com")
    error_message = "container.googleapis.com solo en los net-spoke."
  }
}

run "sin_shared_vpc_host" {
  command = apply

  variables {
    enable_shared_vpc_host = false
  }

  assert {
    condition     = length(google_compute_shared_vpc_host_project.this) == 0 && length(google_project_iam_member.projects_host_iam) == 0
    error_message = "Con enable_shared_vpc_host = false no debe crearse host ni permiso."
  }
}

run "permiso_acotado_de_sa_tf_projects" {
  command = apply

  assert {
    condition     = google_project_iam_member.projects_host_iam["common_lab"].role == "roles/resourcemanager.projectIamAdmin" && google_project_iam_member.projects_host_iam["common_lab"].member == "serviceAccount:sa-tf-projects@terraform-bnt.iam.gserviceaccount.com"
    error_message = "sa-tf-projects debe recibir projectIamAdmin sobre el host."
  }

  assert {
    condition = alltrue([
      for r in ["roles/compute.networkUser", "roles/container.hostServiceAgentUser", "roles/cloudkms.cryptoKeyEncrypterDecrypter"] :
      strcontains(google_project_iam_member.projects_host_iam["common_lab"].condition[0].expression, "'${r}'")
    ]) && strcontains(google_project_iam_member.projects_host_iam["common_lab"].condition[0].expression, "hasOnly(")
    error_message = "La condición debe limitar a los tres roles de Shared VPC."
  }
}

run "alertas_de_organizacion" {
  command = plan

  assert {
    condition     = toset(keys(module.observability.alert_policy_ids)) == toset(["vpn-down"])
    error_message = "1-org debe crear la alerta de túnel de VPN caído."
  }

  assert {
    condition     = output.asset_feed_topic == null && output.scc_topic == null
    error_message = "El feed de Cloud Asset y las notificaciones de SCC están apagados por defecto."
  }
}

run "feed_y_scc_de_organizacion" {
  command = plan

  variables {
    enable_asset_feed       = true
    enable_scc_notification = true
    alert_emails            = ["ops@banorte.example"]
  }

  assert {
    condition     = length(module.observability.notification_channel_ids) == 1
    error_message = "Debe haber un canal por correo."
  }
}

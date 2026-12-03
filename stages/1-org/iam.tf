locals {
  # Cada grupo: correo (group:) o lista de usuarios (user:). Sensible.
  group_members = {
    for g, v in var.iam_groups : g => (
      length(v.users) > 0 ? [for u in v.users : "user:${u}"] : ["group:${v.email}"]
    )
  }

  # Número de miembros por grupo: no es secreto y define las claves de for_each,
  # que así no contienen correos.
  member_count = { for g in keys(local.group_grants) : g => nonsensitive(max(length(var.iam_groups[g].users), 1)) }

  # Roles por grupo y alcance. Detalle y motivos en README.md.
  group_grants = {
    "grp-org-admins" = {
      scope = "org"
      roles = [
        "roles/resourcemanager.organizationAdmin",
        "roles/resourcemanager.folderAdmin",
        "roles/resourcemanager.projectCreator",
        "roles/orgpolicy.policyAdmin",
      ]
    }
    "grp-network-admins" = {
      scope = "org"
      roles = [
        "roles/compute.networkAdmin",
        "roles/compute.securityAdmin",
        "roles/compute.xpnAdmin",
        "roles/dns.admin",
      ]
    }
    "grp-security-admins" = {
      scope = "org"
      roles = [
        "roles/iam.securityReviewer",
        "roles/orgpolicy.policyViewer",
        "roles/cloudkms.admin",
        "roles/secretmanager.admin",
        "roles/accesscontextmanager.policyAdmin",
        "roles/securitycenter.admin",
        "roles/logging.viewer",
      ]
    }
    "grp-auditores" = {
      scope = "org"
      roles = [
        "roles/iam.securityReviewer",
        "roles/resourcemanager.organizationViewer",
        "roles/resourcemanager.folderViewer",
        "roles/orgpolicy.policyViewer",
        "roles/cloudasset.viewer",
        "roles/logging.viewer",
      ]
    }
    # La facturación se administra en 0-bootstrap (billing_admin_members).
    "grp-billing-admins" = {
      scope = "org"
      roles = ["roles/billing.viewer"]
    }
    # Solo en la carpeta de desarrollo: sin acceso a qa ni prod.
    "grp-devs" = {
      scope = "folder_dev"
      roles = [
        "roles/container.developer",
        "roles/run.developer",
        "roles/compute.viewer",
        "roles/logging.viewer",
        "roles/monitoring.viewer",
      ]
    }
  }

  bindings = merge([
    for g, spec in local.group_grants : {
      for pair in setproduct(spec.roles, range(local.member_count[g])) :
      "${g}/${pair[0]}/${pair[1]}" => { group = g, role = pair[0], index = pair[1], scope = spec.scope }
    }
  ]...)

  org_bindings = { for k, b in local.bindings : k => b if b.scope == "org" }
  dev_bindings = { for k, b in local.bindings : k => b if b.scope == "folder_dev" }

  auditor_bindings = {
    for i in range(local.member_count["grp-auditores"]) : tostring(i) => i
  }
}

resource "google_organization_iam_member" "groups" {
  for_each = local.org_bindings

  org_id = var.org_id
  role   = each.value.role
  member = local.group_members[each.value.group][each.value.index]
}

resource "google_folder_iam_member" "devs" {
  for_each = local.dev_bindings

  folder = google_folder.this["dev"].name
  role   = each.value.role
  member = local.group_members[each.value.group][each.value.index]
}

# Los auditores leen solo la vista completa del bucket de auditoría.
resource "google_project_iam_member" "auditors_log_view" {
  for_each = local.auditor_bindings

  project = module.projects[local.project_key["common_logging"]].project_id
  role    = "roles/logging.viewAccessor"
  member  = local.group_members["grp-auditores"][each.value]

  condition {
    title       = "vista-bucket-de-auditoria"
    description = "Solo la vista _AllLogs del bucket de logs de auditoría."
    expression  = "resource.name == \"${module.log_export.bucket_name}/views/_AllLogs\""
  }
}

# En el modo de proyecto único los desarrolladores no tendrían dónde trabajar: reciben
# los mismos roles en ese proyecto.
resource "google_project_iam_member" "devs_lab_project" {
  for_each = { for k, b in local.dev_bindings : k => b if var.project_layout == "single" }

  project = module.projects[local.project_key["dev_net_spoke"]].project_id
  role    = each.value.role
  member  = local.group_members[each.value.group][each.value.index]
}

# Permisos de sa-tf-security (2-security) sobre los proyectos comunes. KMS, Secret
# Manager y Access Context Manager ya los tiene a nivel organización (0-bootstrap).
resource "google_project_iam_member" "tf_security_backup" {
  project = module.projects[local.project_key["common_backup"]].project_id
  role    = "roles/backupdr.admin" # Crear la bóveda de Backup and DR.
  member  = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["security"]}"
}

# sa-tf-workloads crea el plan de respaldo de VM de 5-workloads/prod en el proyecto de la
# bóveda común (Backup and DR exige que plan y bóveda estén en el mismo proyecto) y lo asocia
# (backupdr.backupPlans.create, backupPlans.use y backupVaults.associate). userv2 es el rol
# más acotado que reúne los tres (backupvaultAdmin no incluye backupPlans.create; sa-tf-org
# no puede crear roles personalizados). Un rol de proyecto cubre toda la bóveda: aceptable
# en el laboratorio, donde solo hay una.
resource "google_project_iam_member" "tf_workloads_backup" {
  project = module.projects[local.project_key["common_backup"]].project_id
  role    = "roles/backupdr.userv2"
  member  = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["workloads"]}"
}

resource "google_project_iam_member" "tf_security_identity" {
  project = module.projects[local.project_key["common_security"]].project_id
  role    = "roles/serviceusage.serviceUsageConsumer" # Crear el agente de servicio de Secret Manager (CMEK).
  member  = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["security"]}"
}

# Shared VPC: el proyecto host se habilita aquí (y no en 3-networks) porque la etapa 3
# se apaga y GCP no deja deshabilitar un host con proyectos de servicio adjuntos.
resource "google_compute_shared_vpc_host_project" "this" {
  for_each = var.enable_shared_vpc_host ? local.host_project_keys : toset([])

  project = module.projects[each.key].project_id
}

# 4-projects otorga sobre el host los roles de red, de GKE y de KMS a los agentes del
# proyecto de servicio. La condición limita lo que sa-tf-projects puede conceder. El rol
# de KMS a nivel proyecto cubre todas las llaves del host: aceptable en el laboratorio.
resource "google_project_iam_member" "projects_host_iam" {
  for_each = var.enable_shared_vpc_host ? local.host_project_keys : toset([])

  project = module.projects[each.key].project_id
  role    = "roles/resourcemanager.projectIamAdmin"
  member  = "serviceAccount:${data.terraform_remote_state.bootstrap.outputs.service_accounts["projects"]}"

  condition {
    title       = "solo-roles-de-shared-vpc"
    description = "4-projects solo puede otorgar los roles que necesita el proyecto de servicio."
    expression  = "api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly(['roles/compute.networkUser', 'roles/container.hostServiceAgentUser', 'roles/cloudkms.cryptoKeyEncrypterDecrypter'])"
  }

  depends_on = [google_compute_shared_vpc_host_project.this]
}

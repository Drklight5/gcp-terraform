# Permisos sobre el proyecto host, no por subred: las subredes son de la etapa 3, que se
# apaga. 1-org da a sa-tf-projects un projectIamAdmin condicionado en el host que solo
# permite otorgar estos tres roles; cualquier otro se rechaza.
locals {
  # Agentes que reciben cada rol sobre el host.
  host_roles = {
    # Usar las subredes del host para crear VM, nodos, balanceadores y conectores.
    network_user = {
      role    = "roles/compute.networkUser"
      agents  = ["apis", "gke", "run", "workloads"]
      enabled = true
    }
    # GKE administra los recursos de red del clúster en el host.
    host_service_agent = {
      role    = "roles/container.hostServiceAgentUser"
      agents  = ["gke"]
      enabled = true
    }
    # Usar las llaves de 2-security. Solo en single: ahí viven en banorte-common-lab, que es
    # el host. En full viven en banorte-common-security: 2-security debe dar este rol sobre
    # sus llaves (key_members) con la salida kms_service_agents.
    kms = {
      role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
      agents  = local.kms_agents
      enabled = local.project_layout == "single"
    }
  }

  # Agentes de servicio que cifran con las llaves (CMEK).
  kms_agents = ["gke", "compute", "sql", "storage", "filestore", "run", "redis", "gkebackup"]

  host_bindings = merge(flatten([
    for app_key, app in local.apps : [
      for rk, r in local.host_roles : {
        for agent in(r.enabled ? r.agents : []) :
        "${app_key}/${rk}/${agent}" => {
          host   = app.host
          role   = r.role
          member = local.agents[app_key][agent]
        }
      }
    ]
  ])...)
}

resource "google_project_iam_member" "host" {
  for_each = local.host_bindings

  project = each.value.host
  role    = each.value.role
  member  = each.value.member

  depends_on = [time_sleep.agents, module.app]
}

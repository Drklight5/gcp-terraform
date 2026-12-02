locals {
  # Servicio que crea el agente -> clave del agente.
  identity_services = {
    gke       = "container.googleapis.com"
    sql       = "sqladmin.googleapis.com"
    filestore = "file.googleapis.com"
    run       = "run.googleapis.com"
    redis     = "redis.googleapis.com"
    gkebackup = "gkebackup.googleapis.com"
  }

  # Dominio de cada agente: service-<número>@<dominio>.iam.gserviceaccount.com.
  # compute-system y cloud-filer existen al habilitar la API; el resto se crea abajo.
  agent_domains = {
    gke       = "container-engine-robot"
    compute   = "compute-system"
    sql       = "gcp-sa-cloud-sql"
    filestore = "cloud-filer"
    run       = "serverless-robot-prod"
    redis     = "cloud-redis"
    gkebackup = "gcp-sa-gkebackup"
  }

  identities = {
    for pair in setproduct(keys(local.apps), keys(local.identity_services)) :
    "${pair[0]}/${pair[1]}" => { app = pair[0], agent = pair[1] }
  }

  # Miembros IAM de los agentes por proyecto de servicio. Los correos se arman con el
  # número del proyecto para no depender de lo que devuelva cada API.
  agents = {
    for k, app in module.app : k => merge(
      {
        for name, domain in local.agent_domains :
        name => "serviceAccount:service-${app.project_number}@${domain}.iam.gserviceaccount.com"
      },
      {
        apis      = "serviceAccount:${app.project_number}@cloudservices.gserviceaccount.com" # Agente de las APIs de Google.
        storage   = "serviceAccount:${data.google_storage_project_service_account.gcs[k].email_address}"
        workloads = "serviceAccount:${local.workloads_sa_email}"
      }
    )
  }
}

# Agentes de servicio que no existen hasta que algo los pide. Se crean aquí para poder
# darles permisos sobre el host antes de que la etapa 5 los use.
resource "google_project_service_identity" "this" {
  provider = google-beta
  for_each = local.identities

  project = module.app[each.value.app].project_id
  service = local.identity_services[each.value.agent]
}

# Agente de Cloud Storage: la lectura lo crea si no existe.
data "google_storage_project_service_account" "gcs" {
  for_each = local.apps

  project = module.app[each.key].project_id

  depends_on = [module.app]
}

# IAM aún no ve las cuentas justo después de crearlas (el primer apply de 2-security
# falló con "Service account ... does not exist").
resource "time_sleep" "agents" {
  create_duration = "90s"

  depends_on = [google_project_service_identity.this, data.google_storage_project_service_account.gcs]
}

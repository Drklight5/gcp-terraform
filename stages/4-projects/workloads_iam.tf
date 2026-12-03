# Roles mínimos de sa-tf-workloads (etapa 5) en cada proyecto de servicio. Ni Owner ni Editor.
locals {
  workloads_roles = {
    # Clústeres y node pools de GKE (modules/gke), sin acceso a los objetos de Kubernetes.
    "roles/container.clusterAdmin" = "GKE"
    # Plantillas, grupos de instancias, autoescaladores y discos (modules/compute-mig).
    "roles/compute.instanceAdmin.v1" = "Compute"
    # Balanceadores, health checks, NEG y certificados (load-balancer).
    "roles/compute.loadBalancerAdmin" = "Balanceadores"
    # Políticas de Cloud Armor y de SSL (cloud-armor).
    "roles/compute.securityAdmin" = "Cloud Armor"
    # Servicios de Cloud Run y su IAM de invocador (modules/cloud-run).
    "roles/run.admin" = "Cloud Run"
    # Instancias, bases de datos y usuarios de Cloud SQL (modules/cloud-sql).
    "roles/cloudsql.admin" = "Cloud SQL"
    # Instancias de Memorystore (modules/memorystore).
    "roles/redis.admin" = "Memorystore"
    # Instancias de Filestore (modules/filestore).
    "roles/file.editor" = "Filestore"
    # Buckets y su IAM (modules/storage).
    "roles/storage.admin" = "Storage"
    # Crear las cuentas de servicio de las apps y su IAM (Workload Identity).
    "roles/iam.serviceAccountAdmin" = "Cuentas de servicio"
    # Asignar esas cuentas a VM, nodos y Cloud Run.
    "roles/iam.serviceAccountUser" = "Cuentas de servicio"
    # Planes de respaldo de GKE (Backup for GKE).
    "roles/gkebackup.admin" = "Backup for GKE"
    # Planes y asociaciones de Backup and DR en el proyecto. La bóveda vive en el proyecto de
    # respaldos: el permiso sobre ella es de 2-security (ver README).
    "roles/backupdr.admin" = "Backup and DR"
    # Política de Binary Authorization del proyecto (modules/gke usa PROJECT_SINGLETON_POLICY_ENFORCE).
    "roles/binaryauthorization.policyEditor" = "Binary Authorization"
    # Canales, alertas, uptime checks y dashboards de Cloud Monitoring (modules/observability).
    "roles/monitoring.editor" = "Monitoring"
    # Métrica basada en logs de los bloqueos de Cloud Armor (modules/observability).
    "roles/logging.configWriter" = "Logging"
  }

  # Roles que sa-tf-workloads puede otorgar a las cuentas de las apps (no a otras).
  workloads_grantable_roles = [
    "roles/artifactregistry.reader",
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
  ]

  workloads_bindings = {
    for pair in setproduct(keys(local.apps), keys(local.workloads_roles)) :
    "${pair[0]}/${pair[1]}" => { app = pair[0], role = pair[1] }
  }
}

resource "google_project_iam_member" "workloads" {
  for_each = local.workloads_bindings

  project = module.app[each.value.app].project_id
  role    = each.value.role
  member  = "serviceAccount:${local.workloads_sa_email}"
}

# La etapa 5 da a las cuentas de las apps sus roles mínimos; la condición limita cuáles.
resource "google_project_iam_member" "workloads_iam_admin" {
  for_each = local.apps

  project = module.app[each.key].project_id
  role    = "roles/resourcemanager.projectIamAdmin"
  member  = "serviceAccount:${local.workloads_sa_email}"

  condition {
    title       = "solo-roles-de-las-apps"
    description = "5-workloads solo puede otorgar a las cuentas de las apps los roles de logs, métricas e imágenes."
    expression  = "api.getAttribute('iam.googleapis.com/modifiedGrantsByRole', []).hasOnly([${join(", ", [for r in local.workloads_grantable_roles : "'${r}'"])}])"
  }
}

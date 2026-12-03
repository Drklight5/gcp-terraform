# El proyecto semilla es el proyecto de cuota y de facturación de las APIs.
provider "google" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

provider "google-beta" {
  project               = local.project_id
  region                = var.primary_region
  user_project_override = true
  billing_project       = var.seed_project_id
}

locals {
  # Etiquetas completas (env, app, owner, cost_center, managed_by) para todo recurso que las acepte.
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  # Llave CMEK de cada servicio, en la región primaria. run y redis no tienen llave propia
  # hasta que 2-security las cree: kms_key_names dice cuál llave existente usa cada uno.
  kms_key_ids = {
    gke       = local.kms_keys_primary["gke"]
    pd        = local.kms_keys_primary["pd"]
    sql       = local.kms_keys_primary["sql"]
    storage   = local.kms_keys_primary["storage"]
    filestore = local.kms_keys_primary["filestore"]
    run       = local.kms_keys_primary[var.kms_key_names.run]
    redis     = local.kms_keys_primary[var.kms_key_names.redis]
  }
}

# ---------------------------------------------------------------------------
# Cuentas de servicio de las cargas. Solo reciben los roles que la condición de
# 4-projects deja otorgar a sa-tf-workloads (logs, métricas, monitoreo e imágenes).
# ---------------------------------------------------------------------------
locals {
  app_service_accounts = {
    for k, enabled in {
      gke = var.enable_gke || var.enable_dr_cluster
      mig = var.enable_mig
      run = var.enable_cloud_run
    } : k => enabled if enabled
  }

  app_service_account_roles = {
    gke = [
      "roles/logging.logWriter",
      "roles/monitoring.metricWriter",
      "roles/monitoring.viewer",
      "roles/stackdriver.resourceMetadata.writer",
      "roles/artifactregistry.reader",
    ]
    mig = [
      "roles/logging.logWriter",
      "roles/monitoring.metricWriter",
    ]
    run = [
      "roles/logging.logWriter",
      "roles/monitoring.metricWriter",
      "roles/artifactregistry.reader",
    ]
  }

  app_service_account_bindings = merge([
    for k in keys(local.app_service_accounts) : {
      for role in local.app_service_account_roles[k] : "${k}/${role}" => { sa = k, role = role }
    }
  ]...)
}

resource "google_service_account" "app" {
  for_each = local.app_service_accounts

  project      = local.project_id
  account_id   = "banorte-${var.environment}-app-${each.key}"
  display_name = "banorte-${var.environment} ${each.key} (${var.environment})"
}

resource "google_project_iam_member" "app" {
  for_each = local.app_service_account_bindings

  project = local.project_id
  role    = each.value.role
  member  = "serviceAccount:${google_service_account.app[each.value.sa].email}"
}

# ---------------------------------------------------------------------------
# Binary Authorization. modules/gke usa PROJECT_SINGLETON_POLICY_ENFORCE: la política del
# proyecto debe existir antes del clúster y permitir las imágenes de sistema de GKE, o
# el clúster no arranca sus pods. Lo demás solo corre si viene del Artifact Registry del
# proyecto.
# ---------------------------------------------------------------------------
resource "google_binary_authorization_policy" "this" {
  count = var.enable_gke || var.enable_dr_cluster ? 1 : 0

  project = local.project_id

  global_policy_evaluation_mode = "ENABLE"

  default_admission_rule {
    evaluation_mode  = "ALWAYS_DENY"
    enforcement_mode = "ENFORCED_BLOCK_AND_AUDIT_LOG"
  }

  dynamic "admission_whitelist_patterns" {
    for_each = concat(
      [
        "gke.gcr.io/**",
        "gcr.io/gke-release/**",
        "gcr.io/google-containers/**",
        "registry.k8s.io/**",
        "k8s.gcr.io/**",
        "${var.primary_region}-docker.pkg.dev/${local.project_id}/**",
      ],
      var.binauthz_allowed_image_patterns,
    )

    content {
      name_pattern = admission_whitelist_patterns.value
    }
  }
}

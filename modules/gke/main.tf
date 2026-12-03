locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  name     = "banorte-${var.environment}-${var.domain}-gke"
  location = var.regional ? var.region : var.zone
}

resource "google_container_cluster" "this" {
  #checkov:skip=CKV_GCP_12:Dataplane V2 (ADVANCED_DATAPATH) ya aplica NetworkPolicy; network_policy no se combina con él.
  #checkov:skip=CKV_GCP_21:resource_labels = local.labels; checkov no resuelve el local.
  #checkov:skip=CKV_GCP_24:PodSecurityPolicy está obsoleta y se retiró de GKE; se usa Pod Security Admission.
  #checkov:skip=CKV_GCP_65:RBAC con Google Groups requiere un grupo de Workspace que este módulo no recibe.
  #checkov:skip=CKV_GCP_69:El clúster se quita su pool por defecto (remove_default_node_pool); GKE_METADATA está en workload_metadata_config del node pool, que sí pasa el check.
  provider = google-beta

  project  = var.project_id
  name     = local.name
  location = local.location

  network    = var.network_id
  subnetwork = var.subnetwork_id

  networking_mode = "VPC_NATIVE"

  # Patrón compatible con todas las versiones de GKE. En 1.36.4+ basta omitir
  # initial_node_count y node_config; el proveedor marca remove_default_node_pool
  # como obsoleto (aviso, no error).
  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = var.deletion_protection

  # El pool por defecto se crea antes de borrarse y la política de la organización
  # constraints/compute.requireShieldedVm también lo evalúa: sin Secure Boot sus nodos no
  # arrancan y el clúster falla. Con GKE 1.36.4+ y sin initial_node_count/node_config este
  # bloque sobra.
  node_config {
    machine_type      = var.machine_type
    disk_size_gb      = var.disk_size_gb
    disk_type         = "pd-standard"
    service_account   = var.service_account_email
    oauth_scopes      = ["https://www.googleapis.com/auth/cloud-platform"]
    boot_disk_kms_key = var.boot_disk_kms_key_id

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }
  }

  datapath_provider           = "ADVANCED_DATAPATH"
  enable_intranode_visibility = true
  enable_shielded_nodes       = true

  resource_labels = local.labels

  release_channel {
    channel = "REGULAR"
  }

  ip_allocation_policy {
    cluster_secondary_range_name  = var.pods_range_name
    services_secondary_range_name = var.services_range_name
  }

  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = var.enable_private_endpoint
    master_ipv4_cidr_block  = var.master_ipv4_cidr_block
  }

  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.master_authorized_networks
      content {
        cidr_block   = cidr_blocks.value.cidr_block
        display_name = cidr_blocks.value.display_name
      }
    }
  }

  master_auth {
    client_certificate_config {
      issue_client_certificate = false
    }
  }

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  binary_authorization {
    evaluation_mode = var.binary_authorization_mode
  }

  database_encryption {
    state    = "ENCRYPTED"
    key_name = var.database_encryption_kms_key_id
  }

  logging_config {
    enable_components = ["SYSTEM_COMPONENTS", "WORKLOADS"]
  }

  monitoring_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  addons_config {
    gke_backup_agent_config {
      enabled = var.enable_backup_plan
    }
  }

  lifecycle {
    precondition {
      condition     = var.regional || startswith(var.zone, "${var.region}-")
      error_message = "zone debe pertenecer a region."
    }

    precondition {
      condition     = !var.enable_backup_plan || var.backup_kms_key_id != null
      error_message = "enable_backup_plan requiere backup_kms_key_id."
    }
  }
}

resource "google_container_node_pool" "this" {
  provider = google-beta

  project            = var.project_id
  name               = "banorte-${var.environment}-${var.domain}-np"
  location           = local.location
  cluster            = google_container_cluster.this.name
  initial_node_count = var.node_count

  autoscaling {
    min_node_count = var.min_node_count
    max_node_count = var.max_node_count
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    machine_type      = var.machine_type
    disk_size_gb      = var.disk_size_gb
    disk_type         = "pd-standard"
    image_type        = "COS_CONTAINERD"
    service_account   = var.service_account_email
    oauth_scopes      = ["https://www.googleapis.com/auth/cloud-platform"]
    boot_disk_kms_key = var.boot_disk_kms_key_id
    resource_labels   = local.labels

    metadata = {
      disable-legacy-endpoints = "true"
    }

    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }
}

resource "google_gke_backup_backup_plan" "this" {
  count    = var.enable_backup_plan ? 1 : 0
  provider = google-beta

  project  = var.project_id
  name     = "banorte-${var.environment}-${var.domain}-gke-backup"
  cluster  = google_container_cluster.this.id
  location = var.region
  labels   = local.labels

  retention_policy {
    backup_retain_days = var.backup_retain_days
  }

  backup_schedule {
    cron_schedule = var.backup_cron_schedule
  }

  backup_config {
    include_volume_data = true
    include_secrets     = true
    all_namespaces      = true

    encryption_key {
      gcp_kms_encryption_key = var.backup_kms_key_id
    }
  }
}

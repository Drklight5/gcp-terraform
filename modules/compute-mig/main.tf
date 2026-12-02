locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  name               = "banorte-${var.environment}-${var.domain}"
  subnetwork_project = coalesce(var.subnetwork_project, split("/", var.subnetwork_id)[1])

  metadata = merge(
    {
      block-project-ssh-keys = "true"
      enable-oslogin         = "TRUE"
    },
    var.startup_script == null ? {} : { startup-script = var.startup_script }
  )
}

resource "google_compute_instance_template" "this" {
  project      = var.project_id
  name_prefix  = "${local.name}-tpl-"
  region       = var.region
  machine_type = var.machine_type
  tags         = var.network_tags
  labels       = local.labels
  metadata     = local.metadata

  can_ip_forward = false

  disk {
    source_image = var.source_image
    auto_delete  = true
    boot         = true
    disk_type    = "pd-standard"
    disk_size_gb = var.disk_size_gb
    labels       = local.labels

    disk_encryption_key {
      kms_key_self_link = var.disk_kms_key_id
    }
  }

  # Sin access_config: las instancias no tienen IP pública.
  network_interface {
    subnetwork         = var.subnetwork_id
    subnetwork_project = local.subnetwork_project
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  service_account {
    email  = var.service_account_email
    scopes = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_region_health_check" "this" {
  project             = var.project_id
  name                = "${local.name}-hc"
  region              = var.region
  check_interval_sec  = var.health_check.check_interval_sec
  timeout_sec         = var.health_check.timeout_sec
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = var.health_check.port
    request_path = var.health_check.request_path
  }

  log_config {
    enable = true
  }
}

resource "google_compute_region_instance_group_manager" "this" {
  project                   = var.project_id
  name                      = "${local.name}-mig"
  region                    = var.region
  base_instance_name        = local.name
  distribution_policy_zones = length(var.distribution_zones) == 0 ? null : var.distribution_zones

  version {
    instance_template = google_compute_instance_template.this.self_link_unique
  }

  dynamic "named_port" {
    for_each = var.named_ports
    content {
      name = named_port.key
      port = named_port.value
    }
  }

  auto_healing_policies {
    health_check      = google_compute_region_health_check.this.id
    initial_delay_sec = var.auto_healing_initial_delay_sec
  }

  update_policy {
    type                           = "PROACTIVE"
    minimal_action                 = "REPLACE"
    most_disruptive_allowed_action = "REPLACE"
    max_surge_fixed                = max(length(var.distribution_zones), 3)
    max_unavailable_fixed          = max(length(var.distribution_zones), 3)
  }
}

resource "google_compute_region_autoscaler" "this" {
  project = var.project_id
  name    = "${local.name}-as"
  region  = var.region
  target  = google_compute_region_instance_group_manager.this.id

  autoscaling_policy {
    min_replicas    = var.min_replicas
    max_replicas    = var.max_replicas
    cooldown_period = var.cooldown_period_sec

    cpu_utilization {
      target = var.cpu_target
    }
  }
}

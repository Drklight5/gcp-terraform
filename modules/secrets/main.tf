locals {
  prefix = "banorte-${var.environment}-${var.domain}"

  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  # Réplicas fijas: región primaria y DR, cada una con su llave CMEK.
  replica_regions = ["us-central1", "us-east4"]

  iam_bindings = merge([
    for name, s in var.secrets : {
      for b in s.iam_members : "${name}/${b.role}/${b.member}" => {
        secret = name
        role   = b.role
        member = b.member
      }
    }
  ]...)
}

# Solo el contenedor del secreto: no hay google_secret_manager_secret_version.
# Los valores se cargan fuera de Terraform (README.md).
resource "google_secret_manager_secret" "this" {
  for_each = var.secrets

  project             = var.project_id
  secret_id           = "${local.prefix}-${each.key}"
  labels              = local.labels
  deletion_protection = var.deletion_protection

  replication {
    user_managed {
      dynamic "replicas" {
        for_each = local.replica_regions

        content {
          location = replicas.value

          customer_managed_encryption {
            kms_key_name = var.kms_key_ids[replicas.value]
          }
        }
      }
    }
  }
}

resource "google_secret_manager_secret_iam_member" "this" {
  for_each = local.iam_bindings

  project   = var.project_id
  secret_id = google_secret_manager_secret.this[each.value.secret].secret_id
  role      = each.value.role
  member    = each.value.member
}

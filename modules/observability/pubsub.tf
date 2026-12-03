# ---------------------------------------------------------------------------
# Temas de Pub/Sub para los cambios de recursos y los hallazgos de SCC, en el
# proyecto de logging. 1-org corre antes que 2-security: sin llave CMEK todavía
# (pubsub_kms_key_id), cifrado administrado por Google.
# ---------------------------------------------------------------------------
locals {
  pubsub_project_id = coalesce(var.pubsub_project_id, var.project_id)
}

resource "google_pubsub_topic" "asset_feed" {
  #checkov:skip=CKV_GCP_83:CMEK opcional con pubsub_kms_key_id; 1-org corre antes que 2-security y aún no hay llave.
  count = var.enable_asset_feed ? 1 : 0

  project                    = local.pubsub_project_id
  name                       = "${local.name}-asset-feed"
  labels                     = local.labels
  kms_key_name               = var.pubsub_kms_key_id
  message_retention_duration = "86400s"
}

resource "google_pubsub_topic" "scc" {
  #checkov:skip=CKV_GCP_83:CMEK opcional con pubsub_kms_key_id; 1-org corre antes que 2-security y aún no hay llave.
  count = var.enable_scc_notification ? 1 : 0

  project                    = local.pubsub_project_id
  name                       = "${local.name}-scc-findings"
  labels                     = local.labels
  kms_key_name               = var.pubsub_kms_key_id
  message_retention_duration = "86400s"
}

# --- Cloud Asset Inventory -------------------------------------------------
# El agente de servicio de Cloud Asset del proyecto de los temas publica los cambios.
resource "google_project_service_identity" "cloudasset" {
  provider = google-beta
  count    = var.enable_asset_feed ? 1 : 0

  project = local.pubsub_project_id
  service = "cloudasset.googleapis.com"
}

# IAM aún no ve las cuentas justo después de crearlas (ver 4-projects y 2-security).
resource "time_sleep" "cloudasset" {
  count = var.enable_asset_feed ? 1 : 0

  create_duration = "90s"

  depends_on = [google_project_service_identity.cloudasset]
}

resource "google_pubsub_topic_iam_member" "asset_feed" {
  count = var.enable_asset_feed ? 1 : 0

  project = local.pubsub_project_id
  topic   = google_pubsub_topic.asset_feed[0].name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${google_project_service_identity.cloudasset[0].email}"

  depends_on = [time_sleep.cloudasset]
}

resource "google_cloud_asset_organization_feed" "this" {
  count = var.enable_asset_feed ? 1 : 0

  billing_project = local.pubsub_project_id
  org_id          = var.org_id
  feed_id         = "${local.name}-cambios"
  content_type    = var.asset_feed_content_type
  asset_types     = var.asset_feed_asset_types

  feed_output_config {
    pubsub_destination {
      topic = google_pubsub_topic.asset_feed[0].id
    }
  }

  depends_on = [google_pubsub_topic_iam_member.asset_feed]
}

# --- Security Command Center -----------------------------------------------
resource "google_scc_v2_organization_notification_config" "this" {
  count = var.enable_scc_notification ? 1 : 0

  organization = var.org_id
  config_id    = "${local.name}-hallazgos"
  location     = "global"
  description  = "Hallazgos de SCC hacia Pub/Sub (${var.scc_filter})."
  pubsub_topic = google_pubsub_topic.scc[0].id

  streaming_config {
    filter = var.scc_filter
  }
}

# SCC publica con su agente de organización, que existe al crear la configuración. Si SCC
# ya le dio el permiso, este binding no cambia nada.
resource "google_pubsub_topic_iam_member" "scc" {
  count = var.enable_scc_notification ? 1 : 0

  project = local.pubsub_project_id
  topic   = google_pubsub_topic.scc[0].name
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:service-org-${var.org_id}@gcp-sa-scc-notification.iam.gserviceaccount.com"

  depends_on = [google_scc_v2_organization_notification_config.this]
}

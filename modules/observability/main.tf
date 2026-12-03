locals {
  labels = merge(var.labels, {
    env        = var.environment
    managed_by = "terraform"
  })

  name = "banorte-${var.environment}-${var.domain}"

  # Prefijo de los recursos de la etapa 5 de este entorno: filtra las métricas cuando
  # varios entornos comparten proyecto de servicio.
  workload_prefix = "banorte-${var.environment}-${var.workload_domain}"

  mig_instance_regex = "${local.workload_prefix}-.*"
  gke_cluster_name   = "${local.workload_prefix}-gke"
  sql_database_regex = ".*:${local.workload_prefix}-.*"

  armor_metric_name = "${local.name}-armor-blocks"

  lb_filter = "metric.type=\"loadbalancing.googleapis.com/https/request_count\" AND resource.type=\"https_lb_rule\" AND resource.label.url_map_name=\"${coalesce(var.lb_url_map_name, "sin-url-map")}\""
}

# ---------------------------------------------------------------------------
# Canales de notificación por correo. Slack: se agrega a mano en la consola
# (Monitoring > Alerting > Edit notification channels) para que su token no quede
# en el estado de Terraform; luego se asocia a las políticas desde la consola.
# ---------------------------------------------------------------------------
resource "google_monitoring_notification_channel" "email" {
  for_each = toset(var.notification_emails)

  project      = var.project_id
  display_name = "${local.name}: ${each.value}"
  type         = "email"
  user_labels  = local.labels

  labels = {
    email_address = each.value
  }
}

# ---------------------------------------------------------------------------
# Uptime check contra el balanceador
# ---------------------------------------------------------------------------
resource "google_monitoring_uptime_check_config" "lb" {
  count = var.enable_uptime_check ? 1 : 0

  project      = var.project_id
  display_name = "${local.name}-lb"
  timeout      = "10s"
  period       = var.uptime_period
  user_labels  = local.labels

  http_check {
    path           = var.uptime_path
    port           = 443
    use_ssl        = true
    validate_ssl   = var.uptime_validate_ssl
    request_method = "GET"
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = var.uptime_host
    }
  }
}

# Bloqueos de Cloud Armor: métrica basada en los logs del balanceador.
resource "google_logging_metric" "armor_blocks" {
  count = var.enable_armor_alerts ? 1 : 0

  project     = var.project_id
  name        = local.armor_metric_name
  description = "Peticiones que Cloud Armor negó (${var.armor_policy_name})."
  filter      = "resource.type=\"http_load_balancer\" AND jsonPayload.enforcedSecurityPolicy.name=\"${var.armor_policy_name}\" AND jsonPayload.enforcedSecurityPolicy.outcome=\"DENY\""

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

# ---------------------------------------------------------------------------
# Alertas. Cada una es una condición de umbral sobre una serie de métricas.
# ---------------------------------------------------------------------------
locals {
  alerts = merge(
    var.enable_mig_alerts ? {
      mig-cpu = {
        title      = "CPU alta en la MIG"
        doc        = "La CPU de las VM de la MIG supera el ${var.thresholds.cpu * 100} % durante ${var.thresholds.cpu_duration_sec / 60} min. Revisar la carga y el máximo del autoescalador (mig_max_replicas)."
        filter     = "metric.type=\"compute.googleapis.com/instance/cpu/utilization\" AND resource.type=\"gce_instance\" AND metric.label.instance_name=monitoring.regex.full_match(\"${local.mig_instance_regex}\")"
        comparison = "COMPARISON_GT"
        threshold  = var.thresholds.cpu
        duration   = "${var.thresholds.cpu_duration_sec}s"
        aligner    = "ALIGN_MEAN"
        reducer    = "REDUCE_MEAN"
        group_by   = []
      }
    } : {},
    var.enable_gke_alerts ? {
      gke-cpu = {
        title      = "CPU alta en los nodos de GKE"
        doc        = "La CPU asignable de los nodos del clúster ${local.gke_cluster_name} supera el ${var.thresholds.cpu * 100} % durante ${var.thresholds.cpu_duration_sec / 60} min. Revisar los pods y el máximo del node pool."
        filter     = "metric.type=\"kubernetes.io/node/cpu/allocatable_utilization\" AND resource.type=\"k8s_node\" AND resource.label.cluster_name=\"${local.gke_cluster_name}\""
        comparison = "COMPARISON_GT"
        threshold  = var.thresholds.cpu
        duration   = "${var.thresholds.cpu_duration_sec}s"
        aligner    = "ALIGN_MEAN"
        reducer    = "REDUCE_MEAN"
        group_by   = ["resource.label.node_name"]
      }
    } : {},
    var.enable_sql_alerts ? {
      sql-down = {
        title      = "Cloud SQL caída"
        doc        = "Una instancia de Cloud SQL de ${var.environment} no responde (database/up = 0). Revisar el estado en la consola y la última operación."
        filter     = "metric.type=\"cloudsql.googleapis.com/database/up\" AND resource.type=\"cloudsql_database\" AND resource.label.database_id=monitoring.regex.full_match(\"${local.sql_database_regex}\")"
        comparison = "COMPARISON_LT"
        threshold  = 1
        duration   = "180s"
        aligner    = "ALIGN_MIN"
        reducer    = null
        group_by   = []
      }
      sql-replica-lag = {
        title      = "Cloud SQL con replicación atrasada"
        doc        = "La réplica de Cloud SQL lleva más de ${var.thresholds.replica_lag_sec} s de retraso. Si es la réplica de DR, el RPO de la recuperación crece."
        filter     = "metric.type=\"cloudsql.googleapis.com/database/replication/replica_lag\" AND resource.type=\"cloudsql_database\" AND resource.label.database_id=monitoring.regex.full_match(\"${local.sql_database_regex}\")"
        comparison = "COMPARISON_GT"
        threshold  = var.thresholds.replica_lag_sec
        duration   = "300s"
        aligner    = "ALIGN_MAX"
        reducer    = null
        group_by   = []
      }
    } : {},
    var.enable_vpn_alerts ? {
      vpn-down = {
        title      = "Túnel de VPN caído"
        doc        = "Un túnel de VPN hacia el datacenter dejó de estar establecido (tunnel_established = 0). Revisar el peer, la clave compartida y la sesión BGP."
        filter     = "metric.type=\"vpn.googleapis.com/tunnel_established\" AND resource.type=\"vpn_gateway\" AND metric.label.tunnel_name=monitoring.regex.full_match(\"${var.vpn_tunnel_name_regex}\")"
        comparison = "COMPARISON_LT"
        threshold  = 1
        duration   = "300s"
        aligner    = "ALIGN_MIN"
        reducer    = null
        group_by   = []
      }
    } : {},
    var.enable_lb_alerts ? {
      lb-5xx = {
        title      = "Errores 5xx en el balanceador"
        doc        = "El balanceador devolvió más de ${var.thresholds.lb_5xx_count} respuestas 5xx en cinco minutos. Revisar la salud de los backends y los logs de Cloud Run o de la MIG."
        filter     = "${local.lb_filter} AND metric.label.response_code_class=500"
        comparison = "COMPARISON_GT"
        threshold  = var.thresholds.lb_5xx_count
        duration   = "0s"
        aligner    = "ALIGN_SUM"
        reducer    = "REDUCE_SUM"
        group_by   = []
      }
    } : {},
    var.enable_armor_alerts ? {
      armor-blocks = {
        title      = "Bloqueos de Cloud Armor"
        doc        = "Cloud Armor negó más de ${var.thresholds.armor_blocks_count} peticiones en cinco minutos (política ${var.armor_policy_name}): posible ataque o regla demasiado estricta. Revisar los logs del balanceador con enforcedSecurityPolicy.outcome = DENY."
        filter     = "metric.type=\"logging.googleapis.com/user/${local.armor_metric_name}\" AND resource.type=\"http_load_balancer\""
        comparison = "COMPARISON_GT"
        threshold  = var.thresholds.armor_blocks_count
        duration   = "0s"
        aligner    = "ALIGN_SUM"
        reducer    = "REDUCE_SUM"
        group_by   = []
      }
    } : {},
    var.enable_uptime_check ? {
      lb-uptime = {
        title      = "El balanceador no responde al uptime check"
        doc        = "El uptime check HTTPS contra ${coalesce(var.uptime_host, "el balanceador")}${var.uptime_path} falla desde más de una ubicación. Revisar el balanceador, sus backends y Cloud Armor."
        filter     = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND metric.label.check_id=\"${one(google_monitoring_uptime_check_config.lb[*].uptime_check_id)}\" AND resource.type=\"uptime_url\""
        comparison = "COMPARISON_GT"
        threshold  = 1
        duration   = "60s"
        aligner    = "ALIGN_NEXT_OLDER"
        reducer    = "REDUCE_COUNT_FALSE"
        group_by   = ["resource.label.*"]
      }
    } : {},
  )
}

resource "google_monitoring_alert_policy" "this" {
  for_each = local.alerts

  project               = var.project_id
  display_name          = "${local.name}: ${each.value.title}"
  combiner              = "OR"
  enabled               = true
  user_labels           = local.labels
  notification_channels = [for c in google_monitoring_notification_channel.email : c.id]

  documentation {
    content   = each.value.doc
    mime_type = "text/markdown"
  }

  conditions {
    display_name = each.value.title

    condition_threshold {
      filter          = each.value.filter
      comparison      = each.value.comparison
      threshold_value = each.value.threshold
      duration        = each.value.duration

      trigger {
        count = 1
      }

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = each.value.aligner
        cross_series_reducer = each.value.reducer
        group_by_fields      = each.value.group_by
      }
    }
  }

  alert_strategy {
    auto_close = "1800s"
  }

  # La métrica de bloqueos de Cloud Armor debe existir antes que su alerta.
  depends_on = [google_logging_metric.armor_blocks]
}

# ---------------------------------------------------------------------------
# Dashboard base. Un gráfico por cada grupo activo, de dos en dos.
# ---------------------------------------------------------------------------
locals {
  charts = concat(
    var.enable_lb_alerts ? [{
      title    = "Tráfico del balanceador (peticiones/s por clase de respuesta)"
      filter   = local.lb_filter
      aligner  = "ALIGN_RATE"
      reducer  = "REDUCE_SUM"
      group_by = ["metric.label.response_code_class"]
    }] : [],
    var.enable_vpn_alerts ? [{
      title    = "Estado de los túneles VPN (1 = establecido)"
      filter   = "metric.type=\"vpn.googleapis.com/tunnel_established\" AND resource.type=\"vpn_gateway\" AND metric.label.tunnel_name=monitoring.regex.full_match(\"${var.vpn_tunnel_name_regex}\")"
      aligner  = "ALIGN_MIN"
      reducer  = "REDUCE_MIN"
      group_by = ["metric.label.tunnel_name"]
    }] : [],
    var.enable_mig_alerts ? [
      {
        title    = "CPU de la MIG"
        filter   = "metric.type=\"compute.googleapis.com/instance/cpu/utilization\" AND resource.type=\"gce_instance\" AND metric.label.instance_name=monitoring.regex.full_match(\"${local.mig_instance_regex}\")"
        aligner  = "ALIGN_MEAN"
        reducer  = "REDUCE_MEAN"
        group_by = []
      },
      {
        title    = "Memoria de la MIG (% usado; requiere el agente de operaciones)"
        filter   = "metric.type=\"agent.googleapis.com/memory/percent_used\" AND resource.type=\"gce_instance\" AND metric.label.state=\"used\" AND metadata.user_labels.\"env\"=\"${var.environment}\""
        aligner  = "ALIGN_MEAN"
        reducer  = "REDUCE_MEAN"
        group_by = []
      },
    ] : [],
    var.enable_gke_alerts ? [
      {
        title    = "CPU de los nodos de GKE"
        filter   = "metric.type=\"kubernetes.io/node/cpu/allocatable_utilization\" AND resource.type=\"k8s_node\" AND resource.label.cluster_name=\"${local.gke_cluster_name}\""
        aligner  = "ALIGN_MEAN"
        reducer  = "REDUCE_MEAN"
        group_by = ["resource.label.node_name"]
      },
      {
        title    = "Memoria de los nodos de GKE"
        filter   = "metric.type=\"kubernetes.io/node/memory/allocatable_utilization\" AND resource.type=\"k8s_node\" AND resource.label.cluster_name=\"${local.gke_cluster_name}\""
        aligner  = "ALIGN_MEAN"
        reducer  = "REDUCE_MEAN"
        group_by = ["resource.label.node_name"]
      },
    ] : [],
    var.enable_sql_alerts ? [{
      title    = "Conexiones de Cloud SQL"
      filter   = "metric.type=\"cloudsql.googleapis.com/database/network/connections\" AND resource.type=\"cloudsql_database\" AND resource.label.database_id=monitoring.regex.full_match(\"${local.sql_database_regex}\")"
      aligner  = "ALIGN_MEAN"
      reducer  = "REDUCE_SUM"
      group_by = ["resource.label.database_id"]
    }] : [],
  )

  dashboard_tiles = [
    for i, c in local.charts : {
      xPos   = (i % 2) * 6
      yPos   = floor(i / 2) * 4
      width  = 6
      height = 4
      widget = {
        title = c.title
        xyChart = {
          dataSets = [{
            plotType = "LINE"
            timeSeriesQuery = {
              timeSeriesFilter = {
                filter = c.filter
                aggregation = {
                  alignmentPeriod    = "60s"
                  perSeriesAligner   = c.aligner
                  crossSeriesReducer = coalesce(c.reducer, "REDUCE_NONE")
                  groupByFields      = c.group_by
                }
              }
            }
          }]
          yAxis = { scale = "LINEAR" }
        }
      }
    }
  ]
}

resource "google_monitoring_dashboard" "this" {
  count = var.enable_dashboard && length(local.charts) > 0 ? 1 : 0

  project = var.project_id
  dashboard_json = jsonencode({
    displayName = "${local.name}: base"
    labels      = local.labels
    mosaicLayout = {
      columns = 12
      tiles   = local.dashboard_tiles
    }
  })
}

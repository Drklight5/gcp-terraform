mock_provider "google" {}
mock_provider "google-beta" {}
mock_provider "time" {}

variables {
  project_id  = "banorte-common-lab-app"
  environment = "dev"
  labels = {
    app         = "landing-zone"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

run "sin_nada_activo" {
  command = plan

  assert {
    condition     = length(google_monitoring_alert_policy.this) == 0 && length(google_monitoring_dashboard.this) == 0 && length(google_monitoring_uptime_check_config.lb) == 0
    error_message = "Sin enable_*, el módulo no crea alertas, dashboard ni uptime check."
  }

  assert {
    condition     = length(google_pubsub_topic.asset_feed) == 0 && length(google_pubsub_topic.scc) == 0
    error_message = "El feed y las notificaciones de SCC están apagados por defecto."
  }
}

run "canales_por_correo" {
  command = plan

  variables {
    notification_emails = ["ops@banorte.example", "seguridad@banorte.example"]
    enable_sql_alerts   = true
  }

  assert {
    condition     = toset(keys(google_monitoring_notification_channel.email)) == toset(["ops@banorte.example", "seguridad@banorte.example"])
    error_message = "Debe haber un canal por correo."
  }

  assert {
    condition     = alltrue([for c in google_monitoring_notification_channel.email : c.type == "email"])
    error_message = "Los canales deben ser de tipo email."
  }

  assert {
    condition     = alltrue([for p in google_monitoring_alert_policy.this : length(p.notification_channels) == 2])
    error_message = "Cada alerta debe notificar a los dos canales."
  }
}

run "alertas_de_workloads" {
  command = plan

  variables {
    enable_mig_alerts   = true
    enable_gke_alerts   = true
    enable_sql_alerts   = true
    enable_lb_alerts    = true
    enable_armor_alerts = true
    enable_uptime_check = true
    lb_url_map_name     = "banorte-dev-app-lb-urlmap"
    armor_policy_name   = "banorte-dev-app-armor"
    uptime_host         = "34.120.0.10"
  }

  assert {
    condition     = toset(keys(google_monitoring_alert_policy.this)) == toset(["mig-cpu", "gke-cpu", "sql-down", "sql-replica-lag", "lb-5xx", "armor-blocks", "lb-uptime"])
    error_message = "Faltan alertas: CPU de MIG y GKE, Cloud SQL caída y réplica atrasada, 5xx, Cloud Armor y uptime."
  }

  assert {
    condition     = alltrue([for p in google_monitoring_alert_policy.this : p.user_labels["managed_by"] == "terraform" && p.user_labels["env"] == "dev"])
    error_message = "Las alertas deben llevar las etiquetas obligatorias."
  }

  assert {
    condition     = length(google_monitoring_uptime_check_config.lb) == 1 && one(google_monitoring_uptime_check_config.lb[0].http_check).use_ssl == true && one(google_monitoring_uptime_check_config.lb[0].http_check).validate_ssl == false
    error_message = "El uptime check va por HTTPS contra el balanceador, sin validar el certificado autofirmado."
  }

  assert {
    condition     = length(google_logging_metric.armor_blocks) == 1 && strcontains(google_logging_metric.armor_blocks[0].filter, "banorte-dev-app-armor") && strcontains(google_logging_metric.armor_blocks[0].filter, "DENY")
    error_message = "La métrica de Cloud Armor cuenta las peticiones negadas de la política."
  }

  assert {
    condition     = length(google_monitoring_dashboard.this) == 1 && strcontains(google_monitoring_dashboard.this[0].dashboard_json, "Conexiones de Cloud SQL") && strcontains(google_monitoring_dashboard.this[0].dashboard_json, "Tráfico del balanceador")
    error_message = "El dashboard debe incluir tráfico del balanceador y conexiones de Cloud SQL."
  }
}

run "filtros_por_entorno" {
  command = plan

  variables {
    environment       = "prod"
    enable_sql_alerts = true
    enable_mig_alerts = true
  }

  assert {
    condition     = strcontains(google_monitoring_alert_policy.this["sql-down"].conditions[0].condition_threshold[0].filter, "banorte-prod-app-") && strcontains(google_monitoring_alert_policy.this["mig-cpu"].conditions[0].condition_threshold[0].filter, "banorte-prod-app-")
    error_message = "Las alertas deben filtrar por los recursos del entorno, porque los tres comparten proyecto."
  }
}

run "vpn_y_dashboard_de_organizacion" {
  command = plan

  variables {
    environment       = "common"
    enable_vpn_alerts = true
  }

  assert {
    condition     = toset(keys(google_monitoring_alert_policy.this)) == toset(["vpn-down"]) && length(google_monitoring_dashboard.this) == 1
    error_message = "Con solo la VPN debe haber la alerta de túnel caído y su dashboard."
  }

  assert {
    condition     = google_monitoring_alert_policy.this["vpn-down"].conditions[0].condition_threshold[0].comparison == "COMPARISON_LT"
    error_message = "El túnel caído es tunnel_established < 1."
  }
}

run "dashboard_apagado" {
  command = plan

  variables {
    enable_dashboard  = false
    enable_sql_alerts = true
  }

  assert {
    condition     = length(google_monitoring_dashboard.this) == 0
    error_message = "Con enable_dashboard = false no se crea el dashboard."
  }
}

run "feed_de_cambios_y_scc" {
  command = plan

  variables {
    environment             = "common"
    org_id                  = "123456789012"
    pubsub_project_id       = "banorte-common-lab"
    enable_asset_feed       = true
    enable_scc_notification = true
  }

  assert {
    condition     = length(google_cloud_asset_organization_feed.this) == 1 && google_cloud_asset_organization_feed.this[0].org_id == "123456789012"
    error_message = "Debe existir el feed de Cloud Asset de la organización."
  }

  assert {
    condition     = length(google_scc_v2_organization_notification_config.this) == 1 && google_scc_v2_organization_notification_config.this[0].organization == "123456789012"
    error_message = "Debe existir la notificación de hallazgos de SCC."
  }

  assert {
    condition     = google_pubsub_topic.scc[0].project == "banorte-common-lab" && google_pubsub_topic.asset_feed[0].project == "banorte-common-lab"
    error_message = "Los temas van en el proyecto de logging."
  }

  assert {
    condition     = alltrue([for t in [google_pubsub_topic.scc[0], google_pubsub_topic.asset_feed[0]] : t.labels["managed_by"] == "terraform"])
    error_message = "Los temas deben llevar las etiquetas obligatorias."
  }

  assert {
    condition     = google_pubsub_topic_iam_member.scc[0].role == "roles/pubsub.publisher" && strcontains(google_pubsub_topic_iam_member.scc[0].member, "gcp-sa-scc-notification")
    error_message = "El agente de SCC debe poder publicar en su tema."
  }
}

run "feed_sin_org_id" {
  command = plan

  variables {
    enable_asset_feed = true
  }

  expect_failures = [var.org_id]
}

run "alerta_lb_sin_url_map" {
  command = plan

  variables {
    enable_lb_alerts = true
  }

  expect_failures = [var.lb_url_map_name]
}

run "uptime_sin_host" {
  command = plan

  variables {
    enable_uptime_check = true
  }

  expect_failures = [var.uptime_host]
}

run "correo_invalido" {
  command = plan

  variables {
    notification_emails = ["no-es-un-correo"]
  }

  expect_failures = [var.notification_emails]
}

run "umbral_invalido" {
  command = plan

  variables {
    thresholds = { cpu = 1.5 }
  }

  expect_failures = [var.thresholds]
}

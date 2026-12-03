# observability

Alertas, uptime check, dashboard y avisos de Cloud Monitoring. Todo es opcional y se enciende con `enable_*`: el mismo módulo sirve para las alertas de la organización (`stages/1-org`) y para las de cada entorno (`stages/5-workloads`).

- Nombres: `banorte-<entorno>-<dominio>-<recurso>` (`dominio` = `obs`).
- Todo lo que acepta etiquetas lleva `env`, `app`, `owner`, `cost_center` y `managed_by` (`user_labels` en alertas, canales y uptime; `labels` en los temas).

## Qué crea

| Recurso | Cuándo | Detalle |
|---|---|---|
| Canal de notificación por correo | Un canal por cada elemento de `notification_emails` | Sin correos, las alertas se crean sin canal |
| Alerta `mig-cpu` | `enable_mig_alerts` | CPU de las VM `banorte-<entorno>-<workload_domain>-*` sobre `thresholds.cpu` durante `cpu_duration_sec` |
| Alerta `gke-cpu` | `enable_gke_alerts` | CPU asignable de los nodos de `banorte-<entorno>-<workload_domain>-gke` |
| Alertas `sql-down` y `sql-replica-lag` | `enable_sql_alerts` | `database/up` < 1 y `replica_lag` sobre `thresholds.replica_lag_sec`, de las instancias del entorno |
| Alerta `vpn-down` | `enable_vpn_alerts` | `tunnel_established` < 1. Va en el proyecto que tiene los túneles |
| Alerta `lb-5xx` | `enable_lb_alerts` | Más de `thresholds.lb_5xx_count` respuestas 5xx en cinco minutos (requiere `lb_url_map_name`) |
| Métrica y alerta `armor-blocks` | `enable_armor_alerts` | Métrica basada en logs (`enforcedSecurityPolicy.outcome = DENY` de la política) y alerta sobre `thresholds.armor_blocks_count` |
| Uptime check y alerta `lb-uptime` | `enable_uptime_check` | HTTPS al 443 de `uptime_host`; con el certificado autofirmado, `uptime_validate_ssl = false` |
| Dashboard base | `enable_dashboard` (por defecto `true`) | Un gráfico por grupo activo: tráfico del balanceador, estado de la VPN, CPU y memoria de MIG y GKE, conexiones de Cloud SQL |
| Temas de Pub/Sub y feed de Cloud Asset Inventory | `enable_asset_feed` | Feed de la organización (`org_id`) hacia un tema en `pubsub_project_id`; el agente de Cloud Asset publica en él |
| Tema de Pub/Sub y notificación de SCC | `enable_scc_notification` | `google_scc_v2_organization_notification_config` con `scc_filter` (por defecto, hallazgos activos HIGH o CRITICAL) |

Las alertas de MIG, GKE y Cloud SQL filtran por el nombre de los recursos del entorno, porque con `project_layout = single` dev, qa y prod comparten proyecto de servicio.

## Lo que no hace

- **Slack.** Se configura a mano en la consola (Monitoring > Alerting > Edit notification channels), para no guardar el token en el estado de Terraform. Después se agrega a las políticas desde la consola.
- **Memoria de la MIG.** El gráfico usa `agent.googleapis.com/memory/percent_used`, que solo existe si las VM tienen el agente de operaciones; sin él queda vacío. La memoria de GKE sí viene de serie.
- **CMEK en los temas.** `pubsub_kms_key_id` es opcional: `1-org` corre antes que `2-security` y aún no hay llave.

## Requisitos (lo que las pruebas no ven)

- **SCC** debe estar activado en la organización (no se activa con Terraform) y la cuenta que aplica necesita `securitycenter.notificationConfigEditor`. Si SCC no puede publicar en el tema, los hallazgos no llegan: revisar el binding de `roles/pubsub.publisher` al agente `service-org-<org_id>@gcp-sa-scc-notification`.
- **Cloud Asset:** `cloudasset.googleapis.com` y `pubsub.googleapis.com` habilitadas en `pubsub_project_id`, y `cloudasset.owner` en la organización para la cuenta que aplica.
- **Alertas:** `roles/monitoring.editor` y `roles/logging.configWriter` (métrica de Cloud Armor) en `project_id`.
- Las métricas de VPN y de Cloud SQL, y el campo `enforcedSecurityPolicy` de los logs, solo se confirman con tráfico real: una alerta con un filtro equivocado se crea sin error y no dispara.

## Uso

```hcl
module "observability" {
  source = "../../modules/observability"

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  notification_emails = ["ops@example.com"]

  enable_sql_alerts   = true
  enable_lb_alerts    = true
  enable_armor_alerts = true
  enable_uptime_check = true

  lb_url_map_name   = module.load_balancer.external_url_map_name
  armor_policy_name = module.cloud_armor.name
  uptime_host       = module.load_balancer.external_ip_address

  labels = { app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
}
```

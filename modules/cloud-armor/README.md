# cloud-armor

Política de Cloud Armor (`google_compute_security_policy`) para los backend services de los balanceadores globales.

- Nombre: `banorte-<entorno>-<dominio>-armor`.
- Reglas WAF preconfiguradas de OWASP (CRS 3.3), todas con `deny(403)`: `sqli` (prioridad 1000), `xss` (1100), `lfi` (1200) y `rce` (1300), con la sensibilidad de `owasp_sensitivity` (1 por defecto).
- Regla `cve-canary` (Log4Shell, 900).
- `rate_based_ban` (2000): por IP, más de `rate_limit.count` peticiones en `interval_sec` reciben 429; con `ban_threshold_count` excesos la IP se bloquea `ban_duration_sec`.
- Regla por defecto (2147483647): permite lo demás.
- `preview = true` deja todas las reglas en vista previa: solo registran. Sirve para afinar antes de bloquear.
- Registro `VERBOSE` y, con `enable_adaptive_protection`, Adaptive Protection (defensa DDoS de capa 7; con Cloud Armor Enterprise tiene costo).
- La política no admite etiquetas (`labels`): es una limitación del recurso.

La política es global: solo se puede adjuntar a backend services de balanceadores externos globales (`modules/load-balancer`).

## Uso

```hcl
module "cloud_armor" {
  source = "../../modules/cloud-armor"

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  rate_limit = { count = 100, interval_sec = 60 }
}

# En el balanceador:
#   security_policy_id = module.cloud_armor.id
```

Prueba rápida del hito de la fase 5 (una petición con un patrón de inyección SQL recibe 403):

```bash
curl -k -s -o /dev/null -w "%{http_code}\n" "https://<ip-del-balanceador>/?id=1%27%20OR%20%271%27=%271"
```

Requiere `roles/compute.securityAdmin` en el proyecto (lo da `4-projects` a `sa-tf-workloads`).

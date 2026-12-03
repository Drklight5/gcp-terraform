# load-balancer

Balanceador de aplicaciones HTTPS global y, como opción, uno interno regional.

## Balanceador global (`enable_external`, por defecto `true`)

`EXTERNAL_MANAGED`: IP global, certificado, política SSL (TLS 1.2 mínimo, perfil `MODERN`), URL map, proxy HTTPS, regla de reenvío en el 443 y un backend service por backend, con registro al 100 %.

- **Certificado** (`ssl_mode`):
  - `self_signed` (por defecto): para demos sin dominio. Se genera con el proveedor `tls` (ECDSA P-256, vigencia `certificate_validity_hours`) y se sube como `google_compute_ssl_certificate`. Los clientes no lo reconocen: se prueba con `curl -k`. **La llave privada queda en el estado**; sirve para demos, no para producción.
  - `managed`: certificado administrado por Google para `domains`. Requiere un dominio real con el DNS apuntando a `external_ip_address`; mientras no apunte, el certificado queda en `PROVISIONING`.
- **Cloud Armor:** `security_policy_id` (salida `id` de `modules/cloud-armor`) se adjunta a todos los backend services globales.
- **Redirección:** `enable_http_redirect` (por defecto `true`) publica el 80 solo para redirigir a HTTPS.
- **Backends** (`backends`): NEG serverless de Cloud Run (`serverless = true`, sin health check) o el grupo de instancias de `modules/compute-mig` (health check HTTP y balanceo `UTILIZATION`). `default_backend` recibe lo que no coincide con ninguna ruta; `paths` manda rutas a otros backends.

## Balanceador interno (`enable_internal`, por defecto `false`)

Balanceador de aplicaciones interno regional (`INTERNAL_MANAGED`) en el 443, con los mismos `backends`, certificado autofirmado regional y política SSL regional. Su IP privada sale de `subnetwork_id`.

Requisitos que este módulo **no** crea (son de la VPC, etapa 3):

1. Una subred **proxy-only** (`purpose = REGIONAL_MANAGED_PROXY`, `role = ACTIVE`) en la región de la VPC.
2. Reglas de firewall de entrada desde esa subred hacia los backends (puerto del grupo de instancias y del health check).

Cloud Armor no se adjunta al interno: la política que crea `modules/cloud-armor` es global.

## Uso

```hcl
module "load_balancer" {
  source = "../../modules/load-balancer"

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  ssl_mode           = "self_signed"
  security_policy_id = module.cloud_armor.id

  backends = {
    run = { group = module.cloud_run.neg_id, serverless = true }
    mig = { group = module.mig.instance_group, paths = ["/vm", "/vm/*"] }
  }
  default_backend = "run"

  labels = { app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
}
```

Roles de `sa-tf-workloads` en el proyecto: `compute.loadBalancerAdmin` y `compute.securityAdmin` (ya los da `4-projects`). Para el balanceador interno hace falta además `compute.networkUser` sobre el host (también lo da `4-projects`).

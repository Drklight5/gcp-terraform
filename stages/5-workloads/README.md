# 5-workloads

Cargas de cada entorno en el proyecto de servicio que creó `4-projects` (`banorte-common-lab-app` con `project_layout = single`): GKE, MIG, Cloud Run, Cloud SQL, Memorystore, Storage, Filestore, Cloud Armor y los balanceadores. Una raíz por entorno en `envs/{dev,qa,prod}`, con prefijo de estado `5-workloads/<entorno>` y promoción dev → qa → prod. Se ejecuta como `sa-tf-workloads`.

Las tres raíces tienen los mismos archivos y solo cambian los valores por defecto de `variables.tf`, la validación de `environment` y las pruebas; `prod` suma `dr.tf` y las variables de DR.

| Archivo | Contenido |
|---|---|
| `remote_state.tf` | Único punto de lectura: `4-projects` (proyecto), `3-networks/<env>` (red, subredes, rangos de GKE) y `2-security` (llaves y secreto) |
| `main.tf` | Proveedores, etiquetas, cuentas de servicio de las cargas y política de Binary Authorization |
| `workloads.tf` | `gke`, `compute-mig`, `cloud-run`, `cloud-sql`, `memorystore`, `storage` y `filestore` |
| `edge.tf` | `cloud-armor` y `load-balancer` |
| `observability.tf` | `observability`: alertas de CPU (MIG y GKE), Cloud SQL, 5xx del balanceador y bloqueos de Cloud Armor; uptime check contra el balanceador; dashboard. `enable_observability` y `alert_emails` (sin correos, las alertas no notifican a nadie) |
| `dr.tf` (solo prod) | Clúster GKE de respaldo en `us-east4` (`enable_dr_cluster`, apagado), su plan de restauración de Backup for GKE y el plan diario de Backup and DR para VM (`modules/backup-dr`, bóveda común de 2-security). Procedimiento: `docs/runbooks/conmutacion-dr.md` |
| `demo.tfvars` | Conjunto pequeño del laboratorio (`-var-file=demo.tfvars`) |

## Qué se crea según el entorno

Lo caro se activa con `enable_*`. El CI no carga `demo.tfvars` ni `terraform.tfvars`: usa los valores por defecto.

| | dev | qa | prod |
|---|---|---|---|
| `deletion_protection` | `false` | `true` | `true` |
| GKE (`enable_gke`) | apagado | zonal | regional, con plan de Backup for GKE |
| Plano de control GKE | `172.16.0.0/28` | `172.16.0.16/28` | `172.16.0.32/28` |
| Cloud SQL | `db-custom-1-3840` ZONAL | `db-custom-1-3840` ZONAL | `db-custom-2-7680` REGIONAL |
| Réplica de DR (`enable_sql_dr_replica`) | apagada | apagada | **encendida** (`us-east4`) |
| Memorystore | BASIC | BASIC | STANDARD_HA |
| Filestore | apagado | apagado | apagado (mínimo 1 TiB) |
| Balanceador interno | apagado | apagado | apagado |

`demo.tfvars` enciende GKE zonal con 1 nodo `e2-medium` y fija Cloud SQL en `db-custom-1-3840` ZONAL.

## Borde

- **Balanceador global:** IP global, certificado, política SSL, URL map, proxy y regla de reenvío en el 443, más el 80 que redirige. Cloud Run recibe lo que no coincide con ninguna ruta; la MIG recibe `/vm` y `/vm/*`. Con `ssl_mode = self_signed` (por defecto) el certificado lo genera el proveedor `tls`; con `managed` hacen falta `lb_domains` reales.
- **Cloud Armor:** `modules/cloud-armor` (OWASP sqli, xss, lfi y rce con 403, `cve-canary` y `rate_based_ban`) adjunto a todos los backend services globales.
- **Cloud Run** tiene ingreso `INTERNAL_LOAD_BALANCER` y `roles/run.invoker` para `allUsers` (`cloud_run_allow_public_invoker`): sin ese rol el balanceador recibe 403 de IAM. Si una política de la organización impide `allUsers`, poner `false` y autorizar a quien corresponda aparte.
- **Hito (5.4):** la app responde por la IP del balanceador y un patrón de inyección SQL recibe 403:

```bash
IP=$(terraform output -raw lb_external_ip)
curl -k -s -o /dev/null -w "%{http_code}\n" "https://$IP/"                              # 200
curl -k -s -o /dev/null -w "%{http_code}\n" "https://$IP/?id=1%27%20OR%20%271%27=%271"  # 403
```

## Roles de `sa-tf-workloads` en el proyecto de servicio

Revisados contra lo que crea esta etapa: `4-projects` (`workloads_iam.tf`) ya los da, no falta ninguno.

| Recurso de esta etapa | Rol que lo cubre |
|---|---|
| Clúster y node pool de GKE | `container.clusterAdmin` |
| Política de Binary Authorization | `binaryauthorization.policyEditor` |
| MIG, plantilla, health check y autoescalador | `compute.instanceAdmin.v1` |
| IP global, certificados, URL map, proxies, reglas de reenvío, backend services y NEG | `compute.loadBalancerAdmin` |
| Política de Cloud Armor y política SSL | `compute.securityAdmin` |
| Servicio de Cloud Run e invocador | `run.admin` |
| Cloud SQL, Memorystore, Filestore, buckets | `cloudsql.admin`, `redis.admin`, `file.editor`, `storage.admin` |
| Cuentas de servicio de las cargas | `iam.serviceAccountAdmin` e `iam.serviceAccountUser` |
| Roles de las cuentas de las cargas | `projectIamAdmin` condicionado a logs, métricas, monitoreo e imágenes (las cuentas solo reciben esos cinco) |
| Plan de Backup for GKE | `gkebackup.admin` |
| Subredes del host (VM, nodos, Cloud Run, balanceador interno) | `compute.networkUser` sobre el host (`host_iam.tf`) |

## Pendientes fuera de esta etapa

Lo que las pruebas con proveedores simulados no ven sale en el primer apply.

**2-security (bloquean el apply):**

1. `secretmanager.secretAccessor` y `secretmanager.viewer` para `sa-tf-workloads` sobre `banorte-common-sec-db-password`, con una versión cargada: Cloud SQL lee la contraseña con un recurso efímero.
2. Llaves `run` y `redis` en `key_names`. Mientras no existan, Cloud Run usa la llave `secrets` y Memorystore la `storage` (`kms_key_names`); al crearlas, poner `{ run = "run", redis = "redis" }`.
3. `backupdr.backupVaults.associate` sobre `banorte-common-bkp-vault`, para el plan de Backup and DR de las VM (`enable_vm_backup_plan`, solo prod). Lo da `1-org` (`roles/backupdr.userv2` a `sa-tf-workloads` en el proyecto de respaldos, donde vive el plan): aplicar `1-org` antes de promover `5-workloads/prod`; sin ese permiso el plan o sus asociaciones fallan en el apply.

**3-networks:**

1. **Firewall de GKE con Shared VPC.** GKE intenta crear sus reglas en el host y su agente no puede (la condición de 1-org solo permite tres roles). Hay que crearlas en la política de red de `envs/<env>` (`modules/firewall`): entrada desde el `/28` del plano de control a los nodos, TCP 443 y 10250. Los health checks ya los permite la política jerárquica. **Sin esto, con `enable_gke` los nodos no se registran.**
2. **Clúster GKE de respaldo (prod, `enable_dr_cluster`):** `3-networks/prod` ya define los rangos `dr-gke-pods` y `dr-gke-services` en la subred DR (aplicar antes) y hace falta la misma regla de entrada que el clúster primario, desde `172.16.0.48/28` (plano de control DR).
3. **Balanceador interno** (`enable_internal_lb`): una subred proxy-only (`REGIONAL_MANAGED_PROXY`) en la VPC y una regla de entrada desde ella hacia los backends. `network-spoke` no la crea.

**Otros:**

- **Cloud SQL:** `ssl_mode` exige certificado de cliente por defecto: conectar con el Cloud SQL Auth Proxy o bajar `sql_ssl_mode` a `ENCRYPTED_ONLY`. Si GCP no ofrece `POSTGRES_18` en la región, bajar `sql_database_version`.
- **Memorystore:** `auth_string` queda en el estado (ver su README). **Filestore:** no se confirmó que `BASIC_HDD` acepte CMEK; si lo rechaza, `filestore_tier = "ZONAL"`.
- **Autofirmado:** la llave privada del certificado queda en el estado. Sirve para la demo, no para producción.
- **Cuotas de la prueba gratuita:** antes del primer apply, revisar `CPUS_ALL_REGIONS`, `IN_USE_ADDRESSES`, `STATIC_ADDRESSES` y `NETWORK_ENDPOINT_GROUPS` del proyecto de servicio.
- **Sin DR de cómputo:** la subred `dr` no tiene rangos secundarios para pods, así que no hay clúster GKE de respaldo; el DR de esta etapa es la réplica de Cloud SQL.

## Orden y apagado

La etapa 3 arriba → apply de la 5 en dev (merge) → promoción manual a qa y prod → prueba → apagar la 5 → apagar la 3. El `destroy` de la conexión de servicios privados (etapa 3) puede fallar unos minutos después de borrar Cloud SQL: esperar y repetir. Para apagar qa y prod hay que poner `deletion_protection = false` en un PR antes del destroy.

## Ejecución local

```bash
cd envs/dev
cp terraform.tfvars.example terraform.tfvars   # completar; está en .gitignore
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=5-workloads/dev"
terraform plan -var-file=demo.tfvars
```

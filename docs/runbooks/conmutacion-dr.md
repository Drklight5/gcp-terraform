# Conmutación de DR de prod (us-central1 → us-east4)

Pasos para mover la carga de prod a la región de DR cuando `us-central1` no está disponible, o para el simulacro. Meta: **RTO de 4 horas** (desde que se declara el desastre hasta que prod atiende tráfico en `us-east4`). Cada paso tiene un presupuesto y un renglón en la tabla de tiempos del final: se llena durante la conmutación.

| Componente | Primario (us-central1) | DR (us-east4) |
|---|---|---|
| Cloud SQL | `banorte-prod-app-pg` (REGIONAL) | `banorte-prod-app-pg-dr`, réplica de lectura (ZONAL), creada con `enable_sql_dr_replica = true` |
| GKE | `banorte-prod-app-gke` (regional) + plan de Backup for GKE `banorte-prod-app-gke-backup` (diario, 30 días) | `banorte-prod-appdr-gke` (zonal), **no existe** hasta `enable_dr_cluster = true`; plan de restauración `banorte-prod-appdr-gke-restore` |
| VM | Plan diario de Backup and DR `banorte-prod-app-vm-diario` (30 días) en la bóveda `banorte-common-bkp-vault` | — |

Variables de los comandos (proyecto de servicio de prod; con `project_layout = single` es el mismo de dev):

```bash
PROJECT=banorte-common-lab-app
PRIMARY=us-central1
DR=us-east4
```

## 0. Antes de empezar (T0 = 00:00)

1. Quien dirige el incidente declara el desastre y anota la hora en la tabla de tiempos. **Aquí empieza el RTO.**
2. Confirmar que la región primaria es la que falla (estado de GCP, consola) y no un problema de la aplicación: la conmutación es costosa de revertir.
3. Tener a mano: acceso a Cloud Shell con un usuario con permisos sobre el proyecto, el repositorio con permiso para abrir PR hacia `main` y la persona que aprueba la promoción de prod.

**Presupuesto: 15 min.**

## 1. Promover la réplica de Cloud SQL

Promover **separa** la réplica del primario: es irreversible (no se vuelve a replicar sin recrearla). Antes, anotar el retraso de réplica para estimar el RPO (si el primario aún responde):

```bash
gcloud sql instances describe banorte-prod-app-pg-dr --project=$PROJECT \
  --format="value(replicaConfiguration,state)"
```

Promover y esperar a que termine:

```bash
gcloud sql instances promote-replica banorte-prod-app-pg-dr --project=$PROJECT
gcloud sql instances describe banorte-prod-app-pg-dr --project=$PROJECT --format="value(state,instanceType)"
# Debe quedar RUNNABLE y CLOUD_SQL_INSTANCE (ya no READ_REPLICA_INSTANCE)
```

Dejar la nueva primaria en alta disponibilidad y con respaldos (la réplica era ZONAL y sin respaldos):

```bash
gcloud sql instances patch banorte-prod-app-pg-dr --project=$PROJECT \
  --availability-type=REGIONAL --backup-start-time=03:00
```

Terraform ya no debe administrar la réplica como réplica. Para no recrearla ni destruirla por accidente, ver "Después de la conmutación".

La IP privada de la nueva primaria sale de `gcloud sql instances describe ... --format="value(ipAddresses[0].ipAddress)"`; la aplicación debe apuntar a ella (secreto o variable de entorno que use la carga).

**Presupuesto: 30 min.**

## 2. Activar el clúster de respaldo con Terraform

Requisitos (se verifican antes del simulacro, no durante la crisis):

- `3-networks/prod` aplicada con los rangos `dr-gke-pods` y `dr-gke-services` en la subred DR.
- Regla de firewall de entrada desde el `/28` del plano de control DR (`172.16.0.48/28`) hacia los nodos, TCP 443 y 10250 (la misma que el clúster primario necesita en `3-networks`).
- Llaves `gke` y `pd` de `us-east4` en `2-security` (ya existen).

Pasos:

1. PR que pone `enable_dr_cluster = true` en `stages/5-workloads/envs/prod` (por ejemplo, en el `terraform.tfvars` de la ejecución o cambiando el valor por defecto) y, solo si hace falta más capacidad, `gke_dr_node_count`.
2. Revisar el plan: debe crear `module.gke_dr` (clúster y node pool en `us-east4-a`), `google_gke_backup_restore_plan.dr` y nada que toque el primario.
3. Aprobar y aplicar la promoción de prod por el flujo normal del CI. **Nadie aplica a mano desde un equipo.**
4. Esperar a que el clúster esté `RUNNING`:

```bash
gcloud container clusters describe banorte-prod-appdr-gke --zone=us-east4-a \
  --project=$PROJECT --format="value(status)"
```

**Presupuesto: 60 min** (la creación de un clúster privado tarda 10-15 min; el resto es PR, revisión y aplicación).

## 3. Restaurar la carga de GKE

Elegir el último respaldo completo y lanzar la restauración con el plan que creó Terraform:

```bash
gcloud container backup-restore backups list \
  --backup-plan=banorte-prod-app-gke-backup --location=$PRIMARY --project=$PROJECT \
  --sort-by=~createTime --limit=3

BACKUP=<nombre-del-respaldo-elegido>
gcloud container backup-restore restores create restore-$(date +%Y%m%d-%H%M) \
  --project=$PROJECT --location=$DR \
  --restore-plan=banorte-prod-appdr-gke-restore \
  --backup=projects/$PROJECT/locations/$PRIMARY/backupPlans/banorte-prod-app-gke-backup/backups/$BACKUP
```

Seguir hasta `SUCCEEDED`:

```bash
gcloud container backup-restore restores list --restore-plan=banorte-prod-appdr-gke-restore \
  --location=$DR --project=$PROJECT
```

Después, escalar y validar:

```bash
gcloud container clusters get-credentials banorte-prod-appdr-gke --zone=us-east4-a --project=$PROJECT
kubectl get pods -A | grep -v Running
kubectl get pvc -A
```

Puntos a comprobar:

- Los pods leen la contraseña de la base de la nueva primaria (paso 1), no de la antigua.
- Los volúmenes se restauraron (`RESTORE_VOLUME_DATA_FROM_BACKUP`); el respaldo diario implica **RPO de hasta 24 h para los datos de los volúmenes** (la base de datos de Cloud SQL tiene un RPO mucho menor, el retraso de réplica).
- Binary Authorization aplica también aquí: las imágenes deben venir del Artifact Registry del proyecto o de la lista de `binauthz_allowed_image_patterns`.
- Si la carga necesita más de `gke_dr_node_count` nodos, subir `min_node_count` del pool o `gke_dr_node_count` por PR.

**Presupuesto: 60 min.**

## 4. Redirigir el tráfico

El balanceador global tiene IP anycast y hoy solo apunta a los backends de la región primaria (MIG y Cloud Run). Para recibir tráfico en DR, **a mano** (queda como pendiente de infraestructura, ver "Limitaciones"):

1. Exponer el servicio de la carga en el clúster DR con un NEG (anotación `cloud.google.com/neg: '{"exposed_ports": {"80":{}}}'` en el Service) y verificar el health check.
2. Agregar ese NEG como backend del backend service del balanceador (con la política de Cloud Armor adjunta, igual que los demás), o, si el cliente entra por DNS, cambiar el registro al endpoint de DR con TTL bajo.
3. Quitar los backends de la región caída para que el balanceador no les reparta peticiones (con la región primaria caída los health checks los sacan solos; hacerlo igual para dejar el estado explícito).

Prueba de aceptación:

```bash
IP=$(terraform output -raw lb_external_ip)   # en stages/5-workloads/envs/prod
curl -k -s -o /dev/null -w "%{http_code}\n" "https://$IP/"                              # 200
curl -k -s -o /dev/null -w "%{http_code}\n" "https://$IP/?id=1%27%20OR%20%271%27=%271"  # 403
```

**Presupuesto: 30 min.**

## 5. Cierre y medición contra el RTO

1. Validar con negocio una operación completa de extremo a extremo (lectura y escritura).
2. Anotar la hora de cierre. **RTO real = hora de cierre − T0. Debe ser ≤ 4 h.**
3. Si algún paso se pasó de su presupuesto, anotar la causa: es el insumo de la mejora.

| Paso | Presupuesto | Inicio | Fin | Real | Notas |
|---|---|---|---|---|---|
| 0. Declaración | 15 min | | | | |
| 1. Promover réplica de Cloud SQL | 30 min | | | | |
| 2. Clúster de respaldo (Terraform) | 60 min | | | | |
| 3. Restaurar la carga de GKE | 60 min | | | | |
| 4. Redirigir el tráfico | 30 min | | | | |
| 5. Validación y cierre | 30 min | | | | |
| **Total** | **3 h 45 min** | | | | **RTO meta: 4 h** |

El presupuesto deja 15 min de margen. Si al terminar el paso 3 ya pasaron 3 h, escalar de inmediato: no quedará margen para el paso 4.

## Después de la conmutación

- **Estado de Terraform.** La réplica ya no es réplica. En `stages/5-workloads/envs/prod`, quitarla del estado y apagar el flag en el mismo PR, para que un plan no intente destruirla ni recrearla:

  ```bash
  terraform state rm 'module.cloud_sql[0].google_sql_database_instance.dr_replica[0]'
  # y en el PR: enable_sql_dr_replica = false
  ```

  Si la primaria original se recupera, **no** volver a promoverla: reconstruir el estado deseado con una réplica nueva (ver "Retorno").
- **Retorno (failback).** Con la región original sana: crear una réplica de Cloud SQL de la nueva primaria en `us-central1`, esperar a que alcance, promoverla en una ventana de mantenimiento y repetir los pasos 3 y 4 en sentido contrario; después volver a crear la réplica de DR y apagar `enable_dr_cluster`.
- **Costo.** El clúster de respaldo cuesta mientras exista: apagarlo (`enable_dr_cluster = false`) en cuanto termine el simulacro.

## Limitaciones conocidas

- **Respaldos de GKE en la región primaria.** El plan `banorte-prod-app-gke-backup` guarda los respaldos en `us-central1`. Si la región falla por completo, puede no ser posible leerlos. Mitigación pendiente: mover el plan de respaldo a `us-east4` (la ubicación del plan es independiente de la del clúster).
- **Balanceador sin backend en DR.** El paso 4 es manual hasta que `modules/load-balancer` acepte un backend de DR.
- **Artifact Registry.** Si las imágenes viven solo en `us-central1`, el clúster DR las descarga de ahí: replicarlas a `us-east4` antes de depender de ellas.
- **Plan de Backup and DR para VM** protege las VM listadas en `backup_vm_ids` (las de la MIG son efímeras y no se listan). La restauración de VM se hace desde la bóveda con Backup and DR (`gcloud backup-dr`), fuera de este flujo.
- Tiempos del runbook: son presupuestos, no mediciones. El primer simulacro los reemplaza con valores reales.

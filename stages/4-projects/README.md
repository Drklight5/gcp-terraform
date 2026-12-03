# 4-projects

Proyecto de servicio de Shared VPC para las cargas de la etapa 5 (GKE, VM, Cloud Run, Cloud SQL, Memorystore, Filestore). Se ejecuta como `sa-tf-projects` (creada en `0-bootstrap`), lee `0-bootstrap` y `1-org` con `terraform_remote_state` (solo en `remote_state.tf`) y **no lee `3-networks`**: la etapa 3 se prende y se apaga, y esta no. Por eso los permisos de red se dan sobre el proyecto host y no sobre cada subred.

Es una sola raíz, sin `envs/`: se aplica con el entorno `org` de GitHub y no se promueve a qa ni prod.

## Qué crea

La disposición la define `project_layout` de `1-org`:

| `project_layout` | Proyecto de servicio | Carpeta | Se adjunta a |
|---|---|---|---|
| `single` | `banorte-common-lab-app` | `common` | `banorte-common-lab` |
| `full` | `banorte-<env>-app-core` (dev, qa, prod) | la de su entorno | `banorte-<env>-net-spoke` |

Con `project_id_suffix` el ID termina en `-<sufijo>`. Cada proyecto lo crea `modules/project-factory` con las APIs de GKE, Compute, Cloud Run, Cloud SQL, Memorystore, Filestore, Storage, Backup for GKE, Backup and DR, Artifact Registry y Binary Authorization (más IAM, Logging y Monitoring). El módulo también crea `google_compute_shared_vpc_service_project` y el presupuesto opcional.

### Permisos sobre el proyecto host (`host_iam.tf`)

`sa-tf-projects` solo puede otorgar sobre el host tres roles: lo limita la condición `solo-roles-de-shared-vpc` que le pone `1-org`.

| Rol | A quién | Para qué |
|---|---|---|
| `compute.networkUser` | Agente de las APIs de Google (`<número>@cloudservices.gserviceaccount.com`), agentes de GKE y de Cloud Run, y `sa-tf-workloads` | Crear VM, nodos, balanceadores y conectores en las subredes del host |
| `container.hostServiceAgentUser` | Agente de GKE | Que GKE administre los recursos de red del clúster en el host |
| `cloudkms.cryptoKeyEncrypterDecrypter` | Agentes de GKE, Compute, Cloud SQL, Cloud Storage, Filestore, Cloud Run, Memorystore y Backup for GKE | Usar las llaves de `2-security` (CMEK). **Solo con `single`** |

El rol de KMS a nivel proyecto cubre todas las llaves del host. Para el laboratorio está bien.

Los agentes que no existen hasta que algo los pide (GKE, Cloud SQL, Filestore, Cloud Run, Memorystore y Backup for GKE) se crean con `google_project_service_identity`, y el de Cloud Storage con `google_storage_project_service_account`. Hay una espera de 90 s (`time_sleep`) antes de darles permisos: IAM tarda en ver las cuentas recién creadas.

### KMS con `project_layout = full`

Con `full` las llaves viven en `banorte-common-security`, no en el host, así que aquí **no** se da KMS sobre el host. La salida `kms_service_agents` lista, por entorno, los agentes que necesitan las llaves. Hay que pasarlos a `key_members` de `2-security` (ver pendientes abajo). Con `single` la salida existe, pero los agentes ya tienen el rol sobre `banorte-common-lab`.

### Roles de `sa-tf-workloads` en el proyecto de servicio (`workloads_iam.tf`)

Los mínimos para la etapa 5. No tiene Owner ni Editor.

| Rol | Para qué |
|---|---|
| `container.clusterAdmin` | Clústeres y node pools de GKE (`modules/gke`), sin acceso a los objetos de Kubernetes |
| `compute.instanceAdmin.v1` | Plantillas, MIG regionales, autoescaladores y discos (`modules/compute-mig`) |
| `compute.loadBalancerAdmin` | Balanceadores, health checks y NEG serverless |
| `compute.securityAdmin` | Políticas de Cloud Armor y de SSL |
| `run.admin` | Servicios de Cloud Run y su IAM de invocador |
| `cloudsql.admin` | Instancias, bases de datos y usuarios de Cloud SQL |
| `redis.admin` | Instancias de Memorystore |
| `file.editor` | Instancias de Filestore |
| `storage.admin` | Buckets y su IAM |
| `iam.serviceAccountAdmin` | Crear las cuentas de servicio de las apps y su IAM (Workload Identity) |
| `iam.serviceAccountUser` | Asignar esas cuentas a VM, nodos y Cloud Run |
| `gkebackup.admin` | Planes de respaldo de GKE |
| `backupdr.admin` | Planes y asociaciones de Backup and DR en el proyecto (la bóveda está en otro proyecto: ver pendientes) |
| `binaryauthorization.policyEditor` | Política de Binary Authorization del proyecto: `modules/gke` usa `PROJECT_SINGLETON_POLICY_ENFORCE` y la etapa 5 crea la política |
| `monitoring.editor` | Canales, alertas, uptime checks y dashboards de Cloud Monitoring (`modules/observability`) |
| `logging.configWriter` | Métrica basada en logs de los bloqueos de Cloud Armor |
| `resourcemanager.projectIamAdmin`, **con condición** | Que la etapa 5 dé a las cuentas de las apps roles de logs, métricas e imágenes. La condición `hasOnly` limita a `logging.logWriter`, `monitoring.metricWriter`, `monitoring.viewer`, `stackdriver.resourceMetadata.writer` y `artifactregistry.reader` |

## Salidas para la etapa 5

| Salida | Contenido |
|---|---|
| `app_project_ids` | ID del proyecto de servicio por entorno (`dev`, `qa`, `prod`). Con `single`, el mismo en los tres |
| `app_project_numbers` | Número de proyecto por entorno |
| `host_project_ids` | Proyecto host por entorno, leído de `1-org` |
| `kms_service_agents` | Agentes de servicio que usan las llaves, por entorno y servicio |

## Presupuesto

`enable_budget` (por defecto `false`) crea un presupuesto por proyecto con `budget_amount` y `budget_currency`. Requiere `roles/billing.costsManager` para `sa-tf-projects` (ya lo da `0-bootstrap`) y `billingbudgets.googleapis.com` en el proyecto semilla.

## Pendientes para 2-security (Val)

Esta etapa no puede dar estos permisos: las llaves, el secreto y la bóveda viven en el proyecto de seguridad y de respaldos.

1. **Con `full`:** pasar `kms_service_agents` a `key_members` (por servicio: `sql`, `storage`, `filestore`, `pd`, `gke`). Los agentes de Cloud Run, Memorystore y Backup for GKE no tienen clave propia en `key_names`; hay que decidir con qué llave cifran.
2. **Bóveda de Backup and DR** (`banorte-common-bkp-vault`, en el proyecto de respaldos): dar a `sa-tf-workloads` `backupdr.backupVaults.associate` sobre la bóveda, para que la etapa 5 asocie sus planes.
3. **Contraseña de Cloud SQL:** dar a `sa-tf-workloads` `roles/secretmanager.secretAccessor` sobre el secreto `banorte-common-sec-db-password`: la etapa 5 lo lee con un recurso efímero durante el apply. Como pasó con `vpn-shared-secret` (`stages/2-security/secrets.tf`), el recurso efímero consulta antes la versión (`versions.get`), así que hace falta también `roles/secretmanager.viewer` sobre ese secreto.

## Para la etapa 5

En Shared VPC, GKE intenta crear reglas de firewall en el proyecto host. O se le da al agente de GKE permiso para administrarlas en el host, o se crean las reglas por adelantado y se acepta el aviso. Se decide en la 5.4.

## Ejecución

Requiere `0-bootstrap`, `1-org` (con `shared_vpc_host_project_ids`) y `2-security` aplicados.

```bash
cp terraform.tfvars.example terraform.tfvars   # completar; está en .gitignore
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=4-projects"
terraform plan
```

Se aplica desde el CI como `sa-tf-projects`, con el entorno `org`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.16.0 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 8.10 |
| <a name="requirement_google-beta"></a> [google-beta](#requirement\_google-beta) | ~> 8.10 |
| <a name="requirement_time"></a> [time](#requirement\_time) | ~> 0.13 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_google"></a> [google](#provider\_google) | 8.12.0 |
| <a name="provider_google-beta"></a> [google-beta](#provider\_google-beta) | 8.12.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |
| <a name="provider_time"></a> [time](#provider\_time) | 0.14.2 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_app"></a> [app](#module\_app) | ../../modules/project-factory | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [google-beta_google_project_service_identity.this](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_project_service_identity) | resource |
| [google_project_iam_member.host](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.workloads](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.workloads_iam_admin](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [time_sleep.agents](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep) | resource |
| [google_storage_project_service_account.gcs](https://registry.terraform.io/providers/hashicorp/google/latest/docs/data-sources/storage_project_service_account) | data source |
| [terraform_remote_state.bootstrap](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |
| [terraform_remote_state.org](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_billing_account"></a> [billing\_account](#input\_billing\_account) | Cuenta de facturación de los proyectos de servicio (XXXXXX-XXXXXX-XXXXXX). | `string` | n/a | yes |
| <a name="input_budget_amount"></a> [budget\_amount](#input\_budget\_amount) | Monto del presupuesto de cada proyecto (entero, en budget\_currency). | `number` | `1000` | no |
| <a name="input_budget_currency"></a> [budget\_currency](#input\_budget\_currency) | Moneda del presupuesto (ISO 4217); debe coincidir con la de la cuenta de facturación. | `string` | `"MXN"` | no |
| <a name="input_deletion_policy"></a> [deletion\_policy](#input\_deletion\_policy) | Política de borrado de los proyectos de servicio: PREVENT, ABANDON o DELETE. | `string` | `"PREVENT"` | no |
| <a name="input_enable_budget"></a> [enable\_budget](#input\_enable\_budget) | Crea un presupuesto de facturación por proyecto de servicio. Requiere billing.costsManager para sa-tf-projects (0-bootstrap) y billingbudgets.googleapis.com en el proyecto semilla. | `bool` | `false` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. env lo fija la etapa por proyecto y managed\_by a terraform. | `map(string)` | <pre>{<br/>  "app": "landing-zone",<br/>  "cost_center": "0000",<br/>  "owner": "equipo-plataforma"<br/>}</pre> | no |
| <a name="input_primary_region"></a> [primary\_region](#input\_primary\_region) | Región primaria de los proveedores: us-central1 o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_project_id_suffix"></a> [project\_id\_suffix](#input\_project\_id\_suffix) | Sufijo opcional (hasta 6 caracteres) para los IDs de proyecto, p. ej. "a1b2" da banorte-common-lab-app-a1b2. Útil si un ID ya está tomado. | `string` | `""` | no |
| <a name="input_state_bucket"></a> [state\_bucket](#input\_state\_bucket) | Bucket de estado de Terraform (salida tfstate\_bucket de 0-bootstrap). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_app_project_ids"></a> [app\_project\_ids](#output\_app\_project\_ids) | ID del proyecto de servicio de cada entorno (dev, qa, prod). Con project\_layout = single los tres son banorte-common-lab-app. |
| <a name="output_app_project_numbers"></a> [app\_project\_numbers](#output\_app\_project\_numbers) | Número del proyecto de servicio de cada entorno (dev, qa, prod). |
| <a name="output_host_project_ids"></a> [host\_project\_ids](#output\_host\_project\_ids) | Proyecto host de Shared VPC de cada entorno (dev, qa, prod), leído de 1-org. |
| <a name="output_kms_service_agents"></a> [kms\_service\_agents](#output\_kms\_service\_agents) | Agentes de servicio que usan las llaves, por entorno y servicio (serviceAccount:<correo>). Con project\_layout = full, 2-security debe darles cryptoKeyEncrypterDecrypter con key\_members; con single ya lo tienen sobre el host. |
<!-- END_TF_DOCS -->

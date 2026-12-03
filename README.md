# gcp-terraform

Datacenter virtual en Google Cloud Platform (GCP) con Terraform. Incluye jerarquía de organización, red compartida hub-and-spoke, cómputo, almacenamiento, bases de datos, seguridad, observabilidad, respaldo y conectividad con el datacenter físico existente.

## Contenido

1. [Requisitos previos](#requisitos-previos)
2. [Organización de prueba](#organización-de-prueba)
3. [Carpeta bootstrap y proyecto semilla](#carpeta-bootstrap-y-proyecto-semilla)
4. [Permisos de facturación](#permisos-de-facturación)
5. [Orden de despliegue](#orden-de-despliegue)
6. [Cómo destruir](#cómo-destruir)
7. [Pruebas](#pruebas)
8. [Versionado de módulos](#versionado-de-módulos)
9. [Validación en pull requests](#validación-en-pull-requests)
10. [Estructura y documentación](#estructura-y-documentación)

## Requisitos previos

| Herramienta | Versión | Para qué |
|---|---|---|
| Terraform | `~> 1.16.0` | Todas las etapas y módulos |
| Proveedores `hashicorp/google` y `google-beta` | `~> 8.10` | `.terraform.lock.hcl` se versiona |
| `gcloud` CLI | cualquiera reciente | Autenticación, habilitar APIs del proyecto semilla, cargar secretos |
| `tflint`, `checkov` | — | Se ejecutan en `pr-validate.yml`; antes de terminar una tarea, también en local |
| `terraform-docs` | — | Genera el README de cada módulo |
| Conftest | — | Políticas de `policies/` (`conftest verify --policy policies`) |
| Python 3 | — | Scripts de `.github/scripts` y sus pruebas |
| Go | el de `tests/integration/go.mod` | Solo para las pruebas de integración |

En GCP hace falta:

- Una **organización** de Google Cloud y una **cuenta de facturación** (ver [Organización de prueba](#organización-de-prueba)).
- Una identidad humana que ejecute `0-bootstrap`: `roles/resourcemanager.organizationAdmin`, `roles/billing.admin`, `roles/iam.workloadIdentityPoolAdmin` y `roles/owner` en el proyecto semilla (o roles equivalentes).
- Los seis grupos de `iam_groups` (`grp-org-admins`, `grp-network-admins`, `grp-security-admins`, `grp-devs`, `grp-auditores`, `grp-billing-admins`); si IAM no acepta un grupo, se dan listas de usuarios (ver `stages/1-org/README.md`).
- Un repositorio de GitHub con las variables, secretos y entornos (`org`, `dev`, `qa`, `prod`) de la sección [Validación en pull requests](#validación-en-pull-requests). `prod` y `org` deben tener revisores obligatorios.

Reglas de trabajo del repositorio (`CLAUDE.md`): etiquetas obligatorias `env`, `app`, `owner`, `cost_center` y `managed_by = "terraform"`; regiones `us-central1` (primaria) y `us-east4` (DR); sin secretos en código ni en tfvars (se leen de Secret Manager).

## Organización de prueba

Lo que el código supone de la organización:

- Es **independiente**: sin Cloud Identity ni ID de cliente de Workspace (`stages/1-org/README.md`, `enable_domain_restriction`). Los grupos del laboratorio pueden ser Grupos de Google (`@googlegroups.com`).
- La cuenta de facturación admite pocos proyectos vinculados (5, contando el semilla): por eso `1-org` usa por defecto `project_layout = single` (un proyecto común, `banorte-common-lab`, y uno de servicio, `banorte-common-lab-app`).
- Las políticas de organización afectan a **todos** los proyectos de la organización; en un laboratorio conviene que sea una organización dedicada.

Pasos para tenerla lista:

1. Crear la organización de Google Cloud y anotar su ID numérico (`org_id`). <!-- TODO: documentar cómo se creó la organización de prueba (dominio o cuenta usada); no está en el repositorio. -->
2. Crear o elegir la cuenta de facturación y anotar su ID (`billing_account`, formato `XXXXXX-XXXXXX-XXXXXX`).
3. Crear los seis grupos y reunir sus correos. <!-- TODO: indicar qué dominio/grupos se usan realmente. -->
4. Crear a mano la carpeta `bootstrap` y el proyecto semilla ([siguiente sección](#carpeta-bootstrap-y-proyecto-semilla)).

## Carpeta bootstrap y proyecto semilla

La carpeta `bootstrap` y el proyecto semilla **no los crea Terraform en el primer apply**: existen antes y `0-bootstrap` los **importa**. Es el huevo y la gallina: el estado de Terraform vive en un bucket que está en el proyecto semilla.

Datos que el código fija:

| Recurso | Valor |
|---|---|
| Carpeta | `bootstrap`, bajo la organización (`bootstrap_folder_id`, número sin `folders/`) |
| Proyecto semilla | ID `terraform-bnt` (`seed_project_id`), nombre visible `banorte-bootstrap-seed` (`seed_project_name`), dentro de la carpeta `bootstrap` y vinculado a la cuenta de facturación |

Creación manual (con una identidad con los roles de [Requisitos previos](#requisitos-previos)):

```bash
gcloud resource-manager folders create --display-name=bootstrap --organization=<org_id>
gcloud projects create terraform-bnt --name=banorte-bootstrap-seed --folder=<bootstrap_folder_id>
gcloud billing projects link terraform-bnt --billing-account=<billing_account>
gcloud services enable serviceusage.googleapis.com cloudresourcemanager.googleapis.com cloudbilling.googleapis.com iam.googleapis.com storage.googleapis.com --project=terraform-bnt
```

<!-- TODO: confirmar que estos fueron los pasos reales con los que se crearon la carpeta y el proyecto semilla (el repositorio solo documenta que "ya existen y se importan"). -->

Cómo los importa la etapa 0 (`stages/0-bootstrap/main.tf`):

```hcl
import {
  to = google_folder.bootstrap
  id = "folders/${var.bootstrap_folder_id}"
}

import {
  to = module.seed_project.google_project.this
  id = var.seed_project_id
}
```

- Se completa `terraform.tfvars` (`org_id`, `bootstrap_folder_id`, `seed_project_id`, `seed_project_name`, `billing_account`, `github_repo`, `region`, `billing_admin_members`) y se revisa en el plan **qué cambia sobre ambos recursos** antes de aplicar: la carpeta y el proyecto se adoptan con sus atributos actuales, y el plan no debe proponer reemplazarlos.
- El bucket de estado no existe en la primera ejecución: comentar el bloque `gcs` de `backend.tf`, aplicar, descomentarlo y ejecutar `terraform init -migrate-state`.
- Tras el apply, `0-bootstrap` crea la llave y el bucket de estado `banorte-bootstrap-seed-tfstate` (CMEK), las cuentas `sa-tf-*`, y Workload Identity Federation para el repositorio. Las salidas `wif_provider`, `tfstate_bucket` y `service_accounts` alimentan las variables de GitHub (`WIF_PROVIDER`, `STATE_BUCKET`, `SA_TF_*`).

## Permisos de facturación

Terraform no administra la cuenta de facturación; los permisos sobre ella se dan en `0-bootstrap` (a mano) y en `1-org`.

| Quién | Rol | Dónde | Para qué |
|---|---|---|---|
| Quien ejecuta `0-bootstrap` | `roles/billing.admin` | Cuenta de facturación | Otorgar los roles siguientes |
| `grp-billing-admins` | `roles/billing.admin` | Cuenta de facturación (`billing_admin_members`, `0-bootstrap`) | Administrar la facturación; ninguna cuenta de Terraform la administra |
| `grp-billing-admins` | `roles/billing.viewer` | Organización (`1-org`) | Ver costos |
| `sa-tf-org` (1-org) | `roles/billing.user` | Cuenta de facturación | Vincular los proyectos comunes |
| `sa-tf-projects` (4-projects) | `roles/billing.user` | Cuenta de facturación | Vincular los proyectos de servicio |
| `sa-tf-projects` (4-projects) | `roles/billing.costsManager` | Cuenta de facturación | Crear presupuestos (`enable_budget`) |
| `sa-tf-security`, `sa-tf-networks`, `sa-tf-workloads` | ninguno | — | No crean proyectos ni presupuestos |
| `grp-org-admins`, `grp-network-admins`, `grp-security-admins`, `grp-devs`, `grp-auditores` | ninguno sobre la cuenta | — | — |

Los roles de las cuentas `sa-tf-*` sobre la organización están tabulados en `stages/0-bootstrap/README.md`; los de los grupos, en `stages/1-org/README.md`.

## Orden de despliegue

Cada etapa lee la anterior con `terraform_remote_state`.

| Orden | Etapa | Entornos | Propósito |
|-------|-------|----------|-----------|
| 0 | `stages/0-bootstrap` | — | Proyecto semilla, bucket de estado GCS y cuentas de servicio de Terraform. |
| 1 | `stages/1-org` | — | Jerarquía de carpetas, políticas de organización y roles base. |
| 2 | `stages/2-security` | — | KMS, Secret Manager, VPC Service Controls y exportación de logs. |
| 3 | `stages/3-networks` | dev → qa → prod | Hub y spokes VPC, firewall, DNS, conectividad híbrida y Cloud IDS. |
| 4 | `stages/4-projects` | — (entorno `org`) | Proyecto(s) de servicio con facturación y APIs habilitadas. |
| 5 | `stages/5-workloads` | dev → qa → prod | GKE, Cloud Run, Cloud SQL, Memorystore, Storage, balanceadores, observabilidad y respaldo. |

Dentro de las etapas 3 y 5, los entornos se despliegan en orden: `dev`, luego `qa`, luego `prod`. `4-projects` es una sola raíz, sin `envs/`.

Los comandos locales siguen el mismo patrón en todas; solo cambian la carpeta y el prefijo del estado (`<etapa>` o `<etapa>/<entorno>`):

```bash
cd stages/<etapa>[/envs/<entorno>]
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=<prefijo>"
terraform plan
```

En el flujo normal solo `0-bootstrap` se aplica a mano; las etapas 1 a 5 las aplica el workflow [`apply`](.github/workflows/README.md) como la cuenta `sa-tf-*` de cada etapa. Se ejecutan los comandos locales de abajo para planificar; `terraform apply` lo corre una persona solo en `0-bootstrap` (o donde el workflow no llegue).

### 0 · bootstrap (a mano)

```bash
cd stages/0-bootstrap
cp terraform.tfvars.example terraform.tfvars   # completar
terraform init
terraform plan
terraform apply          # tras revisar el plan, en particular los import
```

Luego se cargan en GitHub las variables `WIF_PROVIDER`, `STATE_BUCKET`, `GCP_SEED_PROJECT`, `SA_TF_ORG`, `SA_TF_SECURITY`, `SA_TF_NETWORKS`, `SA_TF_PROJECTS`, `SA_TF_WORKLOAD` y los secretos `GCP_ORG_ID`, `GCP_BILLING_ACCOUNT`, `GCP_IAM_GROUPS`. Las APIs de cada etapa que deben estar habilitadas en el proyecto semilla están en `stages/0-bootstrap/README.md`.

### 1 · org

```bash
cd stages/1-org
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=1-org"
terraform plan
```

Carpetas, políticas de organización, proyectos comunes, auditoría e IAM de grupos. Se aplica con el entorno `org`. Revisa antes las políticas de organización: afectan a toda la organización.

### 2 · security

```bash
cd stages/2-security
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=2-security"
terraform plan
```

Después de aplicar, **carga a mano** el valor de la clave de la VPN (antes de la etapa 3):

```bash
openssl rand -base64 32 | gcloud secrets versions add banorte-common-sec-vpn-shared-secret --project=<proyecto-de-seguridad> --data-file=-
```

### 3 · networks

Orden: `hub`, `onprem-sim` (solo demo), y luego `envs/dev`, `envs/qa`, `envs/prod`.

```bash
cd stages/3-networks/hub
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=3-networks/hub"
terraform plan
# después onprem-sim (prefijo 3-networks/onprem-sim) y envs/<entorno> (prefijo 3-networks/<entorno>)
```

La secuencia exacta con el workflow (VPN, DNS por entorno, promoción a qa y prod) está en `stages/3-networks/README.md`. Esta etapa se apaga y enciende por costo (ver [Cómo destruir](#cómo-destruir)).

### 4 · projects

```bash
cd stages/4-projects
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=4-projects"
terraform plan
```

### 5 · workloads

```bash
cd stages/5-workloads/envs/dev        # luego qa y prod
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=5-workloads/dev"
terraform plan
```

Lo caro se activa con `enable_*` (por defecto apagado en dev). `demo.tfvars` fija el conjunto pequeño del laboratorio (`-var-file=demo.tfvars`; el CI no lo carga). En prod, antes del primer apply, ver los pendientes de `stages/4-projects/README.md` y `stages/5-workloads/README.md`.

### Promoción a qa y prod

```bash
gh workflow run apply.yml -f etapa=3-networks -f entorno=qa
gh workflow run apply.yml -f etapa=5-workloads -f entorno=prod
```

Una ejecución promueve una etapa. Ver [.github/workflows/README.md](.github/workflows/README.md).

## Cómo destruir

> **Destruir es irreversible y lo ejecuta una persona**, nunca una automatización sin revisión (`CLAUDE.md`: el asistente no ejecuta `terraform destroy`). Antes de cada destroy, revisa `terraform plan -destroy`.

**Entorno dev efímero** (costo): el workflow [`ephemeral-dev`](.github/workflows/README.md) destruye `5-workloads/dev` y luego `3-networks/dev`, y los vuelve a aplicar en orden inverso. `4-projects` no se toca: un proyecto borrado deja su ID reservado unos 30 días.

**Destrucción manual**, en el orden inverso al de despliegue, con la cuenta `sa-tf-*` de cada etapa o una identidad equivalente:

```bash
# 5 -> 4 -> 3 -> 2 -> 1 -> 0; en 3 y 5, prod -> qa -> dev, y en 3 el hub después de los entornos
cd stages/5-workloads/envs/prod
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=5-workloads/prod"
terraform plan -destroy
terraform destroy
```

Lo que lo impide a propósito:

- `deletion_protection = true` en Cloud SQL y GKE de qa y prod: ponerlo en `false` y aplicar antes.
- `deletion_policy = PREVENT` en los proyectos (`project-factory`): cambiar a `DELETE` y aplicar primero.
- Los key rings y llaves de KMS no se pueden borrar en GCP y tienen `prevent_destroy`; la bóveda de respaldos tiene `deletion_policy = PREVENT`.
- Un bucket de logs de auditoría **bloqueado** (`log_bucket_locked = true`) no se puede borrar hasta que venzan sus logs.
- Cloud SQL deja ocupada la conexión de servicios privados unos minutos: si el destroy de la red falla, espera y reintenta.
- Un proyecto borrado deja su ID reservado unos 30 días.

<!-- TODO: documentar el procedimiento completo de destrucción de la organización de prueba (0-bootstrap, bucket de estado con CMEK) cuando se pruebe de principio a fin; hoy no está verificado. -->

## Pruebas

| Qué | Comando |
|---|---|
| Formato y validación | `terraform fmt -check -recursive` y `terraform validate` en la carpeta |
| Pruebas de un módulo o etapa (`mock_provider`, sin credenciales) | `terraform init -backend=false && terraform test` en `modules/<módulo>` o en la raíz de una etapa |
| Lint y seguridad | `tflint` y `checkov -d <carpeta>` |
| Políticas OPA | `conftest verify --policy policies` |
| Scripts de CI | `python -m unittest discover --start-directory .github/scripts/tests` |
| Integración (Terratest, **crea y destruye recursos reales**) | `cd tests/integration && go test -v -timeout 80m ./...` con `ITEST_FOLDER_ID` e `ITEST_BILLING_ACCOUNT` |

Antes de terminar una tarea: `terraform fmt`, `validate`, `test`, `tflint` y `checkov`. Las pruebas de integración crean un proyecto efímero por prueba (storage, network-spoke, cloud-sql) y lo destruyen; en CI solo corren a mano con el workflow `integration` (`.github/workflows/README.md`).

## Versionado de módulos

Las etapas hoy referencian los módulos por ruta relativa (`source = "../../modules/kms"`), de modo que un cambio en un módulo llega a todas las raíces que lo usan en el mismo PR. Para fijar versiones, cada módulo se etiqueta de forma independiente con Git:

```
modules/<nombre>/vX.Y.Z      # por ejemplo: modules/kms/v1.2.0
```

Versionado semántico por módulo:

- **MAJOR**: cambio incompatible (variable obligatoria nueva, salida eliminada, recurso que se recrea).
- **MINOR**: función nueva compatible (variable opcional con valor por defecto).
- **PATCH**: corrección sin cambio de interfaz.

Publicar una versión (tras el merge a `main`, con `terraform test` en verde y el README regenerado con terraform-docs):

```bash
git checkout main && git pull
git tag -a modules/kms/v1.2.0 -m "kms 1.2.0: <resumen>"
git push origin modules/kms/v1.2.0
```

Referenciarla desde una etapa:

```hcl
module "kms" {
  source = "git::https://github.com/<owner>/<repo>.git//modules/kms?ref=modules/kms/v1.2.0"
  # ...
}
```

- Se separa la ruta del módulo (`//modules/kms`) de la referencia (`?ref=` con la etiqueta completa, barras incluidas).
- Se cambia de versión con un PR que modifica `ref`; `pr-plan` muestra el efecto en cada raíz.
- No se mueve ni se reescribe una etiqueta publicada (tampoco con push forzado): se publica una versión nueva.

<!-- TODO: no hay etiquetas modules/*/v* publicadas todavía y todas las etapas usan rutas relativas; decidir cuándo migrar (probablemente al promocionar módulos a qa y prod) y si el CI debe crear las etiquetas. -->

## Validación en pull requests

| Workflow | Qué hace |
|---|---|
| `pr-validate.yml` | `fmt`, `validate`, `test`, `tflint` y `checkov` de las carpetas modificadas, sin credenciales. |
| `pr-plan.yml` | `plan` de cada etapa y entorno modificados, [políticas OPA](policies/README.md), costo con Infracost y un comentario en el PR. |

`pr-plan.yml`:

- Planifica `stages/1-org` a `stages/5-workloads`. `stages/0-bootstrap` se aplica a mano y queda fuera.
- Un cambio en los archivos comunes de una etapa 3 a 5 planifica todas sus raíces (los tres entornos y, en `3-networks`, `hub` y `onprem-sim`); un cambio en un módulo, las raíces que lo usan. Las raíces sin recursos se omiten.
- Se autentica con Workload Identity Federation e impersona la cuenta de la etapa.
- Falla si falla el plan o alguna política. Un fallo de Infracost solo se reporta.
- El check a exigir en la protección de `main` es `pr-plan`.
- Los PR de forks y de Dependabot no se planifican (sin credenciales); si tocan una etapa con recursos, el check falla.

Configuración del repositorio en GitHub:

| Tipo | Nombre |
|---|---|
| Variables | `WIF_PROVIDER`, `STATE_BUCKET`, `GCP_SEED_PROJECT`, `SA_TF_ORG`, `SA_TF_SECURITY`, `SA_TF_NETWORKS`, `SA_TF_PROJECTS`, `SA_TF_WORKLOAD` |
| Secretos | `GCP_ORG_ID`, `GCP_BILLING_ACCOUNT`, `INFRACOST_API_KEY`, `GCP_IAM_GROUPS` |

Los `*.tfvars` no se versionan: en CI solo llegan `org_id`, `billing_account`, `seed_project_id`, `state_bucket`, `iam_groups` y `environment` (en las raíces `envs/`) como `TF_VAR_*`. Las demás variables necesitan un valor por defecto.

`GCP_IAM_GROUPS` es el JSON de la variable `iam_groups` de `1-org` (correos de los seis grupos, ver `stages/1-org/README.md`), por ejemplo `{"grp-org-admins":{"email":"..."}, ... ,"grp-billing-admins":{"users":["..."]}}`. Sin él, `1-org` falla en el plan sin cambiar nada.

El repositorio es público: la cuenta de facturación, el ID de la organización y los correos (salvo los de cuentas de servicio) se enmascaran en logs y comentario, y no se publica el plan como artefacto.

## Estructura y documentación

- `modules/`: módulos reutilizables, sin backend.
- `stages/`: raíces de despliegue.
- `policies/`: políticas de organización y reglas de validación.
- `tests/`: pruebas de integración (Terratest).
- `scripts/`: `demo-up.sh`, `demo-down.sh` y `check-orphans.sh` para levantar y bajar la demo de un entorno y detectar recursos que cobran por hora.
- [`docs/adr/`](docs/adr/README.md): decisiones de arquitectura (regiones, GKE o VM, CI/CD, PostgreSQL, NCC, Private Service Connect).
- [`docs/runbooks/`](docs/runbooks/README.md): procedimientos operativos (alta de proyecto de aplicación, rotación de llaves, respuesta a drift, conmutación a DR).
- [`docs/diagramas/`](docs/diagramas/README.md): diagramas de arquitectura 1 a 4 (las imágenes las agrega una persona).
- `.github/workflows/`: CI/CD ([README](.github/workflows/README.md)): `pr-validate`, `pr-plan`, `apply`, `drift`, `ephemeral-dev` e `integration`.

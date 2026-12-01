# gcp-terraform

Datacenter virtual en Google Cloud Platform (GCP) con Terraform. Incluye jerarquía de organización, red compartida hub-and-spoke, cómputo, almacenamiento, bases de datos, seguridad, observabilidad, respaldo y conectividad con el datacenter físico existente.

## Orden de despliegue
Cada etapa lee la anterior con `terraform_remote_state`.

| Orden | Etapa | Entornos | Propósito |
|-------|-------|----------|-----------|
| 0 | `stages/0-bootstrap` | — | Proyecto semilla, bucket de estado GCS y cuentas de servicio de Terraform. |
| 1 | `stages/1-org` | — | Jerarquía de carpetas, políticas de organización y roles base. |
| 2 | `stages/2-security` | — | KMS, Secret Manager, VPC Service Controls y exportación de logs. |
| 3 | `stages/3-networks` | dev → qa → prod | Hub y spokes VPC, firewall, DNS, conectividad híbrida y Cloud IDS. |
| 4 | `stages/4-projects` | dev → qa → prod | Proyectos por aplicación con facturación y APIs habilitadas. |
| 5 | `stages/5-workloads` | dev → qa → prod | GKE, Cloud Run, Cloud SQL, Memorystore, Storage, balanceadores, observabilidad y respaldo. |

Dentro de las etapas 3 a 5, los entornos se despliegan en orden: `dev`, luego `qa`, luego `prod`.

## Inicialización de una etapa

Cada raíz necesita su propio `backend.tf` con `backend "gcs" {}`, también cada `envs/<entorno>`: Terraform no lee el de la carpeta superior.

```bash
cd stages/3-networks/envs/dev
terraform init -backend-config="bucket=<bucket-semilla>" -backend-config="prefix=3-networks/dev"
terraform fmt -check -recursive
terraform validate
terraform plan -var-file=terraform.tfvars
```

Para las etapas 0 a 2 el prefijo es `<etapa>` (por ejemplo `1-org`). En `3-networks`, `hub` y `onprem-sim` (solo demo) usan los prefijos `3-networks/hub` y `3-networks/onprem-sim` y se despliegan antes que los entornos.

`stages/0-bootstrap` lo aplica una persona tras revisar el plan. Las etapas 1 a 5 las aplica el workflow [`apply`](.github/workflows/README.md): en `dev` (y `org`) al hacer merge a `main`, y en `qa` o `prod` por promoción manual.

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

## Estructura

- `modules/`: módulos reutilizables, sin backend.
- `stages/`: raíces de despliegue.
- `policies/`: políticas de organización y reglas de validación.
- `tests/`: pruebas de integración.
- `docs/adr/`, `docs/runbooks/`: decisiones y procedimientos.
- `.github/workflows/`: CI/CD.

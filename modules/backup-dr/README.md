# backup-dr

Bóveda de respaldos de Backup and DR (`google_backup_dr_backup_vault`) con retención mínima configurable.

- **Proveedor:** `google_backup_dr_backup_vault` existe en el proveedor `google` (GA) 8.x, así que el módulo **no usa `google-beta`**. Si una versión futura la quitara del GA, bastaría `provider = google-beta`.
- ID de la bóveda: `banorte-<entorno>-<dominio>-vault`.
- `minimum_retention_days` (7 por defecto) se envía como `backup_minimum_enforced_retention_duration` en segundos. Se puede ampliar después, no reducir; con `force_update = true` se permite ampliarla aunque un plan de respaldo expire antes. El servicio puede imponer límites propios que el módulo no valida.
- `access_restriction` vale `WITHIN_ORGANIZATION` por defecto. CMEK opcional (`kms_key_id`), en la misma región que la bóveda.
- `deletion_policy = PREVENT` por defecto: Terraform no destruye la bóveda. Usa `DELETE` solo en pruebas; una bóveda con respaldos puede no poder borrarse aunque Terraform lo intente.
- No se expone `effective_time` (bloqueo de la bóveda) para no introducir un cambio que no se pueda deshacer.
- **Plan de respaldo (`create_backup_plan`):** plan diario (`banorte-<entorno>-<dominio>-<plan_name>`, regla `diario`) con retención de `backup_retention_days` (30 por defecto), ventana desde `backup_start_hour` y `backup_window_hours` horas. Con la bóveda del módulo, la retención del plan no puede ser menor que `minimum_retention_days`.
- **Asociación (`associations`):** mapa clave => ID del recurso (instancia o disco). El plan y la bóveda deben estar en la misma región. Quien aplica necesita `backupdr.backupVaults.associate` sobre la bóveda.
- **Bóveda existente:** con `create_vault = false` y `existing_vault_id` el plan usa otra bóveda (por ejemplo la común de 2-security) y el módulo no crea ninguna. La bóveda pasó a `count`: un `moved` conserva el estado de quienes ya la tenían.

## Uso

```hcl
module "backup_dr" {
  source = "../../modules/backup-dr"

  project_id             = "banorte-common-bkp-prj"
  environment            = "common"
  domain                 = "bkp"
  minimum_retention_days = 14
  labels                 = { env = "common", app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
}
```

Plan diario sobre una bóveda existente, con una VM asociada:

```hcl
module "backup_dr" {
  source = "../../modules/backup-dr"

  project_id         = "banorte-common-lab-app"
  environment        = "prod"
  domain             = "app"
  create_vault       = false
  existing_vault_id  = "projects/banorte-common-lab/locations/us-central1/backupVaults/banorte-common-bkp-vault"
  create_backup_plan = true
  associations       = { vm1 = google_compute_instance.vm1.id }
  labels             = { env = "prod", app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
}
```

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.16.0 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 8.10 |
| <a name="requirement_google-beta"></a> [google-beta](#requirement\_google-beta) | ~> 8.10 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_google"></a> [google](#provider\_google) | 8.12.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_backup_dr_backup_vault.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/backup_dr_backup_vault) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_restriction"></a> [access\_restriction](#input\_access\_restriction) | Quién puede usar la bóveda: WITHIN\_PROJECT, WITHIN\_ORGANIZATION, UNRESTRICTED o WITHIN\_ORG\_BUT\_UNRESTRICTED\_FOR\_BA. | `string` | `"WITHIN_ORGANIZATION"` | no |
| <a name="input_deletion_policy"></a> [deletion\_policy](#input\_deletion\_policy) | Qué hace Terraform al destruir: PREVENT (falla), DELETE o ABANDON (la quita del estado sin borrarla). DELETE solo en pruebas. | `string` | `"PREVENT"` | no |
| <a name="input_description"></a> [description](#input\_description) | Descripción de la bóveda. | `string` | `"Bóveda de respaldos de la landing zone."` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_force_update"></a> [force\_update](#input\_force\_update) | Permite ampliar la retención mínima aunque el plan de respaldo expire antes (el servicio lo rechaza sin esta opción). | `bool` | `false` | no |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | Llave CMEK de la bóveda (projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>), en la misma región. null usa el cifrado de Google. | `string` | `null` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: env, app, owner, cost\_center. managed\_by se fuerza a terraform. | `map(string)` | n/a | yes |
| <a name="input_location"></a> [location](#input\_location) | Región de la bóveda: us-central1 (primaria) o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_minimum_retention_days"></a> [minimum\_retention\_days](#input\_minimum\_retention\_days) | Retención mínima obligatoria de cada respaldo, en días (entero, al menos 1). Se puede ampliar después, no reducir; el servicio puede imponer sus propios límites. | `number` | `7` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea la bóveda de respaldos. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_backup_vault_id"></a> [backup\_vault\_id](#output\_backup\_vault\_id) | ID de la bóveda (projects/<p>/locations/<l>/backupVaults/<id>). |
| <a name="output_backup_vault_name"></a> [backup\_vault\_name](#output\_backup\_vault\_name) | Nombre corto de la bóveda (banorte-<entorno>-<dominio>-vault). |
| <a name="output_service_account"></a> [service\_account](#output\_service\_account) | Cuenta de servicio de la bóveda, que usan los planes de respaldo. |
<!-- END_TF_DOCS -->

# 2-security

Llaves de cifrado, secretos base, perímetro de VPC Service Controls y bóveda de respaldos. Se ejecuta como `sa-tf-security` (creada en `0-bootstrap`) y lee `0-bootstrap` y `1-org` con `terraform_remote_state`.

Los proyectos salen de las salidas `project_ids` y `project_numbers` de `1-org`, que con `project_layout = single` apuntan todos a `banorte-common-lab`.

## Qué crea

### Llaves (`kms.tf`)
Dos key rings en el proyecto de seguridad, uno por región (`banorte-common-sec-kr-uc1` y `banorte-common-sec-kr-ue4`), con seis llaves cada uno, todas con rotación de 90 días (`7776000s`):

| Llave | Servicio |
|---|---|
| `banorte-common-sec-sql` | Cloud SQL |
| `banorte-common-sec-storage` | Cloud Storage |
| `banorte-common-sec-filestore` | Filestore |
| `banorte-common-sec-pd` | Persistent Disk |
| `banorte-common-sec-gke` | GKE |
| `banorte-common-sec-secrets` | Secret Manager (los secretos usan CMEK) |

- Son recursos directos y no el módulo `kms`: ese crea un solo key ring con una llave, y aquí hacen falta dos key rings con seis llaves.
- Ni los key rings ni las llaves se pueden borrar en Cloud KMS: tienen `prevent_destroy`.
- Los agentes de servicio de Cloud SQL, Storage, Filestore, Compute y GKE viven en los proyectos que usan las llaves, que aún no existen. Se les da permiso con `key_members` (por servicio, en las dos regiones) cuando existan.

### Secretos (`secrets.tf`)
Módulo `secrets`: `db-password`, `api-key`, `jwt-signing-key`, `tls-private-key` y `vpn-shared-secret` (`banorte-common-sec-<nombre>`), replicados en las dos regiones con CMEK. **Sin versiones**: los valores se cargan fuera de Terraform. Se cambian con la variable `secrets`.

Se crea el agente de servicio de Secret Manager (`google_project_service_identity`, proveedor beta) y se le da permiso sobre las llaves `secrets` de las dos regiones, antes de crear los secretos. Entre ambos pasos hay una espera de 90 s (`time_sleep`, proveedor `hashicorp/time`): IAM tarda en ver el agente recién creado y el primer apply falló con `Service account ... does not exist`.

### Perímetro (`perimeter.tf`)
- Política de acceso de la organización (`banorte-landing-zone`). **Solo puede haber una sin ámbito por organización**: si ya existiera, hay que importarla.
- Perímetro de prod con el módulo `vpc-sc`, **en dry run** (`enforce_perimeter = false`): solo registra violaciones. Protege `cloudkms.googleapis.com` y `secretmanager.googleapis.com`.
- Incluye el proyecto de seguridad (llaves y secretos) y los proyectos de `prod_project_numbers` (solo números), que se agregan en la fase 5.
- Regla de entrada para las cinco cuentas de Terraform: sin ella, al aplicar el perímetro se bloquearía la propia administración de las llaves y los secretos. `extra_ingress_policies` agrega más.
- Antes de `enforce_perimeter = true`, revisa en Cloud Logging las violaciones del dry run.

### Respaldos (`backup.tf`)
Bóveda de Backup and DR `banorte-common-bkp-vault` en el proyecto de respaldos, con retención mínima de 7 días (`backup_retention_days`) y `deletion_policy = PREVENT`. Sin CMEK: el agente de la bóveda se crea con ella.

### Clave compartida de la VPN

`vpn-shared-secret` es la clave compartida del túnel VPN hacia el datacenter. La etapa 3 la lee de Secret Manager: aquí solo se crea el contenedor y se dan `secretAccessor` y `viewer` a `sa-tf-networks` solo sobre ese secreto (`viewer` aporta `versions.get`, que el recurso efímero necesita además de `versions.access`; se omite con `create_vpn_secret = false`). El valor se carga **a mano**, después de aplicar esta etapa y antes de la etapa 3:

```bash
openssl rand -base64 32 | gcloud secrets versions add banorte-common-sec-vpn-shared-secret --project=<proyecto-de-seguridad> --data-file=-
```

La clave debe coincidir con la que configure el dispositivo del datacenter. Para que no quede en el estado de la etapa 3, el proveedor 8.x ofrece el recurso efímero `google_secret_manager_secret_version` y el atributo de solo escritura `shared_secret_wo` de `google_compute_vpn_tunnel`.

## Permisos de `sa-tf-security`

| Necesidad | Rol | Dónde | Origen |
|---|---|---|---|
| Key rings, llaves y su IAM | `cloudkms.admin` | organización | `0-bootstrap` |
| Secretos y su IAM | `secretmanager.admin` | organización | `0-bootstrap` |
| Política de acceso y perímetro | `accesscontextmanager.policyAdmin` | organización | `0-bootstrap` |
| Bóveda de respaldos | `backupdr.admin` | proyecto de respaldos | `1-org` |
| Agente de servicio de Secret Manager | `serviceusage.serviceUsageConsumer` | proyecto de seguridad | `1-org` |
| Proyecto de cuota | `serviceusage.serviceUsageConsumer` | proyecto semilla | `0-bootstrap` |

Los dos de `1-org` son nuevos: hay que **aplicar `1-org` antes** que esta etapa. No se verificó contra la API que `serviceUsageConsumer` baste para crear el agente de servicio; si falla con 403, hay que ampliar ese rol.

## Ejecución

Requiere `0-bootstrap` y `1-org` aplicados.

```bash
cp terraform.tfvars.example terraform.tfvars   # completar; está en .gitignore
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=2-security"
terraform plan
```

Se aplica desde el CI como `sa-tf-security`.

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
| <a name="module_backup_dr"></a> [backup\_dr](#module\_backup\_dr) | ../../modules/backup-dr | n/a |
| <a name="module_perimeter_prod"></a> [perimeter\_prod](#module\_perimeter\_prod) | ../../modules/vpc-sc | n/a |
| <a name="module_secrets"></a> [secrets](#module\_secrets) | ../../modules/secrets | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [google-beta_google_project_service_identity.secretmanager](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_project_service_identity) | resource |
| [google_access_context_manager_access_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/access_context_manager_access_policy) | resource |
| [google_kms_crypto_key.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key) | resource |
| [google_kms_crypto_key_iam_member.secretmanager](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_iam_member) | resource |
| [google_kms_crypto_key_iam_member.users](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_crypto_key_iam_member) | resource |
| [google_kms_key_ring.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/kms_key_ring) | resource |
| [time_sleep.secretmanager_identity](https://registry.terraform.io/providers/hashicorp/time/latest/docs/resources/sleep) | resource |
| [terraform_remote_state.bootstrap](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |
| [terraform_remote_state.org](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_backup_deletion_policy"></a> [backup\_deletion\_policy](#input\_backup\_deletion\_policy) | Qué hace Terraform al destruir la bóveda: PREVENT, DELETE o ABANDON. | `string` | `"PREVENT"` | no |
| <a name="input_backup_retention_days"></a> [backup\_retention\_days](#input\_backup\_retention\_days) | Retención mínima de cada respaldo de la bóveda, en días. | `number` | `7` | no |
| <a name="input_create_vpn_secret"></a> [create\_vpn\_secret](#input\_create\_vpn\_secret) | Crea el secreto vpn-shared-secret (clave compartida de la VPN hacia el datacenter) y da acceso de lectura a sa-tf-networks. Solo el contenedor: el valor se carga fuera de Terraform. | `bool` | `true` | no |
| <a name="input_enforce_perimeter"></a> [enforce\_perimeter](#input\_enforce\_perimeter) | false: el perímetro queda en dry run y solo registra violaciones. true: lo aplica. Revisa antes los logs del dry run. | `bool` | `false` | no |
| <a name="input_extra_ingress_policies"></a> [extra\_ingress\_policies](#input\_extra\_ingress\_policies) | Reglas de entrada adicionales del perímetro de prod (mismo formato que ingress\_policies del módulo vpc-sc). Las de las cuentas de Terraform ya se incluyen. | <pre>list(object({<br/>    title = optional(string)<br/>    from = object({<br/>      identity_type = optional(string)<br/>      identities    = optional(list(string), [])<br/>      sources = optional(list(object({<br/>        access_level = optional(string)<br/>        resource     = optional(string)<br/>      })), [])<br/>    })<br/>    to = object({<br/>      resources = optional(list(string), [])<br/>      operations = optional(list(object({<br/>        service_name = string<br/>        method_selectors = optional(list(object({<br/>          method     = optional(string)<br/>          permission = optional(string)<br/>        })), [])<br/>      })), [])<br/>    })<br/>  }))</pre> | `[]` | no |
| <a name="input_key_members"></a> [key\_members](#input\_key\_members) | Cuentas que pueden cifrar y descifrar con una llave (en las dos regiones), por servicio: sql, storage, filestore, pd, gke o secrets. Agentes de servicio como serviceAccount:service-<número>@gcp-sa-cloud-sql.iam.gserviceaccount.com; se agregan cuando existen los proyectos que los usan. | `map(list(string))` | `{}` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. env se fija a common y managed\_by a terraform. | `map(string)` | <pre>{<br/>  "app": "landing-zone",<br/>  "cost_center": "0000",<br/>  "owner": "equipo-plataforma"<br/>}</pre> | no |
| <a name="input_org_id"></a> [org\_id](#input\_org\_id) | ID numérico de la organización. | `string` | n/a | yes |
| <a name="input_primary_region"></a> [primary\_region](#input\_primary\_region) | Región primaria: us-central1 o us-east4 (DR). Región de la bóveda de respaldos; los key rings se crean en las dos. | `string` | `"us-central1"` | no |
| <a name="input_prod_project_numbers"></a> [prod\_project\_numbers](#input\_prod\_project\_numbers) | Números de los proyectos de prod que entran al perímetro (solo dígitos). Se agregan en la fase 5; mientras tanto el perímetro solo protege el proyecto de seguridad. | `list(string)` | `[]` | no |
| <a name="input_protection_level"></a> [protection\_level](#input\_protection\_level) | Nivel de protección de las llaves: SOFTWARE o HSM. | `string` | `"SOFTWARE"` | no |
| <a name="input_rotation_period"></a> [rotation\_period](#input\_rotation\_period) | Rotación de las llaves, en segundos con sufijo 's'. Máximo 90 días (7776000s). | `string` | `"7776000s"` | no |
| <a name="input_secrets"></a> [secrets](#input\_secrets) | Secretos base de las aplicaciones (sin valores): nombre corto => iam\_members (role y member). El ID queda banorte-common-sec-<nombre>. | <pre>map(object({<br/>    iam_members = optional(list(object({<br/>      role   = string<br/>      member = string<br/>    })), [])<br/>  }))</pre> | <pre>{<br/>  "api-key": {},<br/>  "db-password": {},<br/>  "jwt-signing-key": {},<br/>  "tls-private-key": {}<br/>}</pre> | no |
| <a name="input_secrets_deletion_protection"></a> [secrets\_deletion\_protection](#input\_secrets\_deletion\_protection) | Impide borrar los secretos con Terraform. | `bool` | `true` | no |
| <a name="input_state_bucket"></a> [state\_bucket](#input\_state\_bucket) | Bucket de estado de Terraform (salida tfstate\_bucket de 0-bootstrap). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_access_policy_id"></a> [access\_policy\_id](#output\_access\_policy\_id) | ID numérico de la política de acceso de la organización. |
| <a name="output_backup_vault_id"></a> [backup\_vault\_id](#output\_backup\_vault\_id) | ID de la bóveda de respaldos. |
| <a name="output_key_ring_ids"></a> [key\_ring\_ids](#output\_key\_ring\_ids) | IDs de los key rings por región. |
| <a name="output_kms_key_ids"></a> [kms\_key\_ids](#output\_kms\_key\_ids) | IDs de las llaves por región y servicio (sql, storage, filestore, pd, gke, secrets). |
| <a name="output_perimeter_prod_id"></a> [perimeter\_prod\_id](#output\_perimeter\_prod\_id) | ID del perímetro de prod (accessPolicies/<id>/servicePerimeters/<nombre>). |
| <a name="output_perimeter_prod_mode"></a> [perimeter\_prod\_mode](#output\_perimeter\_prod\_mode) | dry\_run o enforced. |
| <a name="output_secret_ids"></a> [secret\_ids](#output\_secret\_ids) | ID completo de cada secreto base (projects/<p>/secrets/<id>), por nombre corto. |
| <a name="output_secret_names"></a> [secret\_names](#output\_secret\_names) | ID corto de cada secreto base, por nombre corto. |
<!-- END_TF_DOCS -->

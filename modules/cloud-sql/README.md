# cloud-sql

Instancia de Cloud SQL para PostgreSQL solo con IP privada, CMEK, respaldos diarios con point-in-time recovery y réplica opcional en la región DR.

- Nombre: `banorte-<entorno>-<dominio>-<name_suffix>` (réplica: `...-dr`).
- **Red:** `ipv4_enabled = false`; la IP sale del acceso a servicios privados de `network_id` (la conexión y el rango los crea `network-spoke`). `allocated_ip_range` fija el rango. `ssl_mode` exige TLS con certificado de cliente por defecto; Cloud SQL Auth Proxy y los conectores lo manejan solos.
- **Disponibilidad:** `availability_type = "ZONAL"` (por defecto) o `"REGIONAL"`. Edición `ENTERPRISE` y `sql_tier = "db-g1-small"` (shared-core, sin SLA): suficiente para la prueba gratuita; en producción usa `db-custom-<cpu>-<mb>`.
- **Flags:** el módulo fija las de registro y pgAudit que pide checkov (CKV_GCP_51-57, 108-111, CKV2_GCP_13). `database_flags` agrega otras; si repite una de esas, se ignora.
- **Réplica DR:** con `enable_dr_replica = true` crea una réplica de lectura en `dr_region`, cifrada con `dr_kms_key_id` (una llave de esa región).
- **Contraseña:** el usuario de la app (`app_user_name`) recibe su contraseña de `app_password_secret_id`. El submódulo `modules/secret` la lee como recurso efímero y llega por `password_wo`, así que no queda en el plan ni en el estado. Para rotarla, carga una versión nueva del secreto y sube `app_password_version`.

## Requisitos para aplicar

- Conexión de acceso a servicios privados en la VPC (`network-spoke`).
- El agente de servicio de Cloud SQL (`service-<número>@gcp-sa-cloud-sql.iam.gserviceaccount.com`) con `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre `kms_key_id` (y `dr_kms_key_id`); se otorga con el módulo `kms`.
- El secreto con al menos una versión (el valor se carga a mano).
- `deletion_protection` es `true` por defecto: hay que ponerlo en `false` y aplicar antes de destruir.

## Uso

```hcl
module "cloud_sql" {
  source = "../../modules/cloud-sql"

  project_id             = "banorte-dev-data-prj"
  environment            = "dev"
  domain                 = "data"
  network_id             = module.network_spoke.network_id
  kms_key_id             = module.kms.crypto_key_id
  app_password_secret_id = "projects/banorte-dev-sec-kms/secrets/banorte-dev-sec-sql-app-password"
  deletion_protection    = false
  labels                 = { app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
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

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_secret"></a> [secret](#module\_secret) | ./modules/secret | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [google_sql_database.app](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database) | resource |
| [google_sql_database_instance.dr_replica](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance) | resource |
| [google_sql_database_instance.primary](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance) | resource |
| [google_sql_user.app](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_user) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allocated_ip_range"></a> [allocated\_ip\_range](#input\_allocated\_ip\_range) | Nombre del rango de acceso a servicios privados para la IP de la instancia. null usa cualquiera de los rangos de la conexión. | `string` | `null` | no |
| <a name="input_app_password_secret_id"></a> [app\_password\_secret\_id](#input\_app\_password\_secret\_id) | ID del secreto de Secret Manager con la contraseña del usuario (projects/<p>/secrets/<n>). Debe tener al menos una versión. | `string` | n/a | yes |
| <a name="input_app_password_version"></a> [app\_password\_version](#input\_app\_password\_version) | Versión de la contraseña. Súbela para rotarla: el atributo es de solo escritura y Terraform no detecta el cambio de valor por sí mismo. | `number` | `1` | no |
| <a name="input_app_user_name"></a> [app\_user\_name](#input\_app\_user\_name) | Usuario de PostgreSQL de la aplicación. | `string` | `"app"` | no |
| <a name="input_availability_type"></a> [availability\_type](#input\_availability\_type) | ZONAL (una zona) o REGIONAL (alta disponibilidad con réplica en espera en otra zona). | `string` | `"ZONAL"` | no |
| <a name="input_backup_retained_count"></a> [backup\_retained\_count](#input\_backup\_retained\_count) | Número de respaldos diarios que se conservan (1-365). | `number` | `7` | no |
| <a name="input_backup_start_time"></a> [backup\_start\_time](#input\_backup\_start\_time) | Hora de inicio del respaldo diario, en UTC (HH:MM). | `string` | `"07:00"` | no |
| <a name="input_database_flags"></a> [database\_flags](#input\_database\_flags) | Flags adicionales de PostgreSQL. Las de auditoría y registro que fija el módulo no se pueden cambiar: si se repiten aquí, se ignoran. | `map(string)` | `{}` | no |
| <a name="input_database_name"></a> [database\_name](#input\_database\_name) | Nombre de la base de datos de la aplicación. | `string` | `"app"` | no |
| <a name="input_database_version"></a> [database\_version](#input\_database\_version) | Versión de PostgreSQL (POSTGRES\_<n>). | `string` | `"POSTGRES_18"` | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Protege la instancia (y la réplica) contra borrado, en Terraform y en la API. | `bool` | `true` | no |
| <a name="input_disk_autoresize_limit_gb"></a> [disk\_autoresize\_limit\_gb](#input\_disk\_autoresize\_limit\_gb) | Tamaño máximo al que crece el disco automáticamente, en GB. 0 no pone límite. | `number` | `50` | no |
| <a name="input_disk_size_gb"></a> [disk\_size\_gb](#input\_disk\_size\_gb) | Tamaño inicial del disco SSD en GB (mínimo 10). | `number` | `10` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_dr_kms_key_id"></a> [dr\_kms\_key\_id](#input\_dr\_kms\_key\_id) | Llave CMEK de la réplica DR, en dr\_region. Obligatoria con enable\_dr\_replica = true. | `string` | `null` | no |
| <a name="input_dr_region"></a> [dr\_region](#input\_dr\_region) | Región de la réplica DR: us-central1 o us-east4, distinta de region. | `string` | `"us-east4"` | no |
| <a name="input_enable_dr_replica"></a> [enable\_dr\_replica](#input\_enable\_dr\_replica) | Crea una réplica de lectura en dr\_region, cifrada con dr\_kms\_key\_id. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | Llave CMEK de la instancia primaria (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la misma región. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo del nombre de la instancia (banorte-<entorno>-<dominio>-<name\_suffix>). | `string` | `"pg"` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC con acceso a servicios privados (projects/<p>/global/networks/<n>). | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea la instancia. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región de la instancia primaria: us-central1 o us-east4. | `string` | `"us-central1"` | no |
| <a name="input_sql_tier"></a> [sql\_tier](#input\_sql\_tier) | Tipo de máquina (edición ENTERPRISE). db-g1-small es shared-core y no tiene SLA; para producción usa db-custom-<cpu>-<memoria>. | `string` | `"db-g1-small"` | no |
| <a name="input_ssl_mode"></a> [ssl\_mode](#input\_ssl\_mode) | TLS de las conexiones. TRUSTED\_CLIENT\_CERTIFICATE\_REQUIRED exige certificado de cliente (lo manejan Cloud SQL Auth Proxy y los conectores); ENCRYPTED\_ONLY solo exige TLS. | `string` | `"TRUSTED_CLIENT_CERTIFICATE_REQUIRED"` | no |
| <a name="input_transaction_log_retention_days"></a> [transaction\_log\_retention\_days](#input\_transaction\_log\_retention\_days) | Días de registros de transacciones para point-in-time recovery (1-7 en ENTERPRISE). | `number` | `7` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_app_user_name"></a> [app\_user\_name](#output\_app\_user\_name) | Usuario de la aplicación. La contraseña está en el secreto app\_password\_secret\_id. |
| <a name="output_connection_name"></a> [connection\_name](#output\_connection\_name) | Nombre de conexión de la primaria (<proyecto>:<región>:<instancia>), para Cloud SQL Auth Proxy o los conectores. |
| <a name="output_database_name"></a> [database\_name](#output\_database\_name) | Nombre de la base de datos de la aplicación. |
| <a name="output_dr_replica_connection_name"></a> [dr\_replica\_connection\_name](#output\_dr\_replica\_connection\_name) | Nombre de conexión de la réplica DR; null sin réplica. |
| <a name="output_dr_replica_private_ip_address"></a> [dr\_replica\_private\_ip\_address](#output\_dr\_replica\_private\_ip\_address) | IP privada de la réplica DR; null sin réplica. |
| <a name="output_instance_name"></a> [instance\_name](#output\_instance\_name) | Nombre de la instancia primaria. |
| <a name="output_private_ip_address"></a> [private\_ip\_address](#output\_private\_ip\_address) | IP privada de la primaria. |
<!-- END_TF_DOCS -->

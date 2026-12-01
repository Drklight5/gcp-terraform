# log-export

Sink de Cloud Logging a nivel organización hacia un bucket de logs central. Crea:

- Un bucket de logs en el proyecto de logging, con retención y bloqueo configurables y CMEK opcional.
- Un sink de organización con `include_children = true` y filtro de logs de auditoría.
- `roles/logging.bucketWriter` para la identidad del sink, con una condición IAM que la limita a ese bucket.

Nombres: `banorte-<entorno>-<dominio>-audit-logs` y `banorte-<entorno>-<dominio>-audit-sink`.

## Requisitos
- Quien aplica necesita `roles/logging.configWriter` en la organización y, en el proyecto de logging, permisos para crear buckets de logs y modificar IAM.
- `logging.googleapis.com` habilitada en el proyecto de logging.
- Los logs de acceso a datos (Data Access) no vienen activados, salvo en BigQuery; se configuran aparte. El módulo solo exporta los que se generen.
- Con `kms_key_id`, la cuenta de servicio de CMEK de Cloud Logging de la organización o del proyecto necesita `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre la llave (módulo `kms`). La llave debe estar en la misma región que el bucket.
- Estos recursos no admiten etiquetas.

## Bloqueo y borrado
- `locked = true` es **irreversible**: ya no se puede cambiar la retención, y el bucket solo se puede borrar cuando está vacío. Déjelo en `false` en pruebas.
- Un bucket borrado queda en estado `DELETE_REQUESTED` durante 7 días; en ese plazo su nombre no se puede reutilizar.

## Uso

```hcl
module "log_export" {
  source = "../../modules/log-export"

  org_id             = var.org_id
  logging_project_id = "banorte-prod-log-prj"
  environment        = "prod"
  domain             = "log"
  retention_days     = 400
  locked             = false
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
| [google_logging_organization_sink.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/logging_organization_sink) | resource |
| [google_logging_project_bucket_config.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/logging_project_bucket_config) | resource |
| [google_project_iam_member.sink_writer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_filter"></a> [filter](#input\_filter) | Filtro del sink. Por defecto exporta todos los logs de auditoría (Cloud Audit Logs). | `string` | `"logName:\"cloudaudit.googleapis.com\""` | no |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | Llave CMEK del bucket de logs (projects/<p>/locations/<l>/keyRings/<kr>/cryptoKeys/<k>), en la misma región. null usa el cifrado de Google. | `string` | `null` | no |
| <a name="input_location"></a> [location](#input\_location) | Región del bucket de logs: us-central1 (primaria) o us-east4 (DR). No se puede cambiar después de crearlo. | `string` | `"us-central1"` | no |
| <a name="input_locked"></a> [locked](#input\_locked) | Bloquea el bucket de logs. IRREVERSIBLE: impide cambiar la retención y borrar el bucket mientras tenga logs. | `bool` | `false` | no |
| <a name="input_logging_project_id"></a> [logging\_project\_id](#input\_logging\_project\_id) | ID del proyecto de logging donde se crea el bucket de logs. | `string` | n/a | yes |
| <a name="input_org_id"></a> [org\_id](#input\_org\_id) | ID numérico de la organización de la que se exportan los logs. | `string` | n/a | yes |
| <a name="input_retention_days"></a> [retention\_days](#input\_retention\_days) | Días de retención de los logs en el bucket (1 a 3650). | `number` | `365` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_bucket_name"></a> [bucket\_name](#output\_bucket\_name) | Ruta del bucket de logs: projects/<p>/locations/<l>/buckets/<b>. |
| <a name="output_destination"></a> [destination](#output\_destination) | Destino configurado en el sink. |
| <a name="output_sink_name"></a> [sink\_name](#output\_sink\_name) | Nombre del sink de la organización. |
| <a name="output_writer_identity"></a> [writer\_identity](#output\_writer\_identity) | Identidad con la que el sink escribe en el bucket de logs. |
<!-- END_TF_DOCS -->

# secrets

Contenedores de secretos de Secret Manager con replicación en `us-central1` y `us-east4`, cifrado CMEK por réplica y permisos por secreto. **No crea versiones**: los valores nunca van en código, `tfvars` ni estado.

- ID del secreto: `banorte-<entorno>-<dominio>-<nombre>`.
- Replicación `user_managed` en las dos regiones permitidas (la automática queda fuera: el OPA la rechaza). Cada réplica usa la llave de su región (`kms_key_ids`).
- `google_secret_manager_secret_iam_member` por cada entrada de `iam_members`. Solo se aceptan `secretAccessor`, `secretVersionAdder` y `viewer`; no se otorgan roles de administración.
- `deletion_protection = true` por defecto; en pruebas, `false` para poder destruir.

## Carga de valores (fuera de Terraform)

```bash
printf '%s' "$VALOR" | gcloud secrets versions add banorte-dev-sec-db-password --project=banorte-dev-sec-prj --data-file=-
```

Quien carga el valor necesita `roles/secretmanager.secretVersionAdder` sobre el secreto (otórgalo con `iam_members`).

## CMEK

El agente de servicio de Secret Manager del proyecto (`service-<número de proyecto>@gcp-sa-secretmanager.iam.gserviceaccount.com`) necesita `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre **las dos llaves** (módulo `kms`). Cada llave debe estar en la región de su réplica.

## Uso

```hcl
module "secrets" {
  source = "../../modules/secrets"

  project_id  = "banorte-common-sec-prj"
  environment = "common"
  domain      = "sec"
  kms_key_ids = {
    "us-central1" = module.kms_uc1.crypto_key_id
    "us-east4"    = module.kms_ue4.crypto_key_id
  }
  secrets = {
    "db-password" = {
      iam_members = [{ role = "roles/secretmanager.secretAccessor", member = "serviceAccount:app@banorte-dev-app-prj.iam.gserviceaccount.com" }]
    }
  }
  labels = { env = "common", app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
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
| [google_secret_manager_secret.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret) | resource |
| [google_secret_manager_secret_iam_member.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/secret_manager_secret_iam_member) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Impide borrar los secretos con Terraform. false solo en pruebas. | `bool` | `true` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_kms_key_ids"></a> [kms\_key\_ids](#input\_kms\_key\_ids) | Llave CMEK de cada réplica: { "us-central1" = <llave>, "us-east4" = <llave> }. Cada llave (projects/<p>/locations/<región>/keyRings/<kr>/cryptoKeys/<k>) debe estar en la región de su réplica. | `map(string)` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: env, app, owner, cost\_center. managed\_by se fuerza a terraform. | `map(string)` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crean los secretos. | `string` | n/a | yes |
| <a name="input_secrets"></a> [secrets](#input\_secrets) | Secretos por crear (nombre corto => configuración). El ID queda banorte-<entorno>-<dominio>-<nombre>. iam\_members: permisos sobre ese secreto (role y member). No lleva valores. | <pre>map(object({<br/>    iam_members = optional(list(object({<br/>      role   = string<br/>      member = string<br/>    })), [])<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_secret_ids"></a> [secret\_ids](#output\_secret\_ids) | ID completo de cada secreto (projects/<p>/secrets/<id>), por nombre corto. |
| <a name="output_secret_names"></a> [secret\_names](#output\_secret\_names) | ID corto de cada secreto (banorte-<entorno>-<dominio>-<nombre>), por nombre corto. |
<!-- END_TF_DOCS -->

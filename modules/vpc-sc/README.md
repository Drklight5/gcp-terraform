# vpc-sc

Perímetro de VPC Service Controls (`google_access_context_manager_service_perimeter`) que se despliega primero en **dry run** y se aplica después con una variable.

- `use_explicit_dry_run_spec = true`. Con `enforce = false` (por defecto) la configuración va en `spec`: el perímetro **solo registra** las violaciones, no bloquea nada. Con `enforce = true` pasa a `status` (aplicada) y se deja de usar `spec`.
- Antes de poner `enforce = true`, revisa en Cloud Logging las violaciones del dry run (`protoPayload.metadata.dryRun = true`) y agrega las reglas que falten.
- `ingress_policies` define reglas de entrada. El ejemplo (`examples/basic`) permite que cuentas de otros proyectos usen las llaves de KMS y los secretos del proyecto `common-security`: `to.resources` con el número de ese proyecto y las operaciones `cloudkms.googleapis.com` y `secretmanager.googleapis.com`.
- `resources` usa **números** de proyecto (`projects/<número>`), no IDs.
- Requiere una política de acceso de la organización (`access_policy_id`), que se crea en la etapa 2.
- Nombre del perímetro: `banorte_<entorno>_<dominio>_perimeter` (el servicio solo admite letras, dígitos y guion bajo). Los perímetros no admiten etiquetas.
- No incluye reglas de salida (`egress_policies`) ni niveles de acceso: solo se pueden referenciar con `access_levels` y en `sources`.

## Uso

```hcl
module "vpc_sc" {
  source = "../../modules/vpc-sc"

  access_policy_id = var.access_policy_id
  environment      = "common"
  domain           = "sec"
  resources        = ["projects/${module.projects.number}"]
  enforce          = false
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
| [google_access_context_manager_service_perimeter.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/access_context_manager_service_perimeter) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_levels"></a> [access\_levels](#input\_access\_levels) | Niveles de acceso que permiten entrar al perímetro: accessPolicies/<id>/accessLevels/<nombre>. | `list(string)` | `[]` | no |
| <a name="input_access_policy_id"></a> [access\_policy\_id](#input\_access\_policy\_id) | Política de acceso de la organización: ID numérico o accessPolicies/<id>. | `string` | n/a | yes |
| <a name="input_description"></a> [description](#input\_description) | Descripción del perímetro. | `string` | `"Perímetro de VPC Service Controls de la landing zone."` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_enforce"></a> [enforce](#input\_enforce) | false: la configuración queda en dry run (spec) y solo registra violaciones. true: pasa a status y bloquea. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_ingress_policies"></a> [ingress\_policies](#input\_ingress\_policies) | Reglas de entrada. from: quién entra (identities como serviceAccount:/user:/group:, identity\_type<br/>ANY\_IDENTITY, ANY\_USER\_ACCOUNT o ANY\_SERVICE\_ACCOUNT, o sources con access\_level o resource).<br/>to: qué alcanza (resources: projects/<número> o "*"; operations: servicio y métodos, "*" para todos).<br/>Ver examples/basic: acceso a las llaves de KMS y los secretos del proyecto common-security. | <pre>list(object({<br/>    title = optional(string)<br/>    from = object({<br/>      identity_type = optional(string)<br/>      identities    = optional(list(string), [])<br/>      sources = optional(list(object({<br/>        access_level = optional(string)<br/>        resource     = optional(string)<br/>      })), [])<br/>    })<br/>    to = object({<br/>      resources = optional(list(string), [])<br/>      operations = optional(list(object({<br/>        service_name = string<br/>        method_selectors = optional(list(object({<br/>          method     = optional(string)<br/>          permission = optional(string)<br/>        })), [])<br/>      })), [])<br/>    })<br/>  }))</pre> | `[]` | no |
| <a name="input_resources"></a> [resources](#input\_resources) | Proyectos dentro del perímetro, por número: projects/<número>. | `list(string)` | n/a | yes |
| <a name="input_restricted_services"></a> [restricted\_services](#input\_restricted\_services) | Servicios protegidos por el perímetro. Por defecto, las llaves de KMS y los secretos. | `list(string)` | <pre>[<br/>  "cloudkms.googleapis.com",<br/>  "secretmanager.googleapis.com"<br/>]</pre> | no |
| <a name="input_vpc_accessible_services"></a> [vpc\_accessible\_services](#input\_vpc\_accessible\_services) | Servicios accesibles desde las redes VPC del perímetro. null no restringe. | <pre>object({<br/>    enable_restriction = optional(bool, true)<br/>    allowed_services   = list(string)<br/>  })</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_mode"></a> [mode](#output\_mode) | dry\_run si la configuración está en spec; enforced si está en status. |
| <a name="output_perimeter_id"></a> [perimeter\_id](#output\_perimeter\_id) | ID del perímetro (accessPolicies/<id>/servicePerimeters/<nombre>). |
| <a name="output_perimeter_name"></a> [perimeter\_name](#output\_perimeter\_name) | Nombre del perímetro (el segmento final del ID). |
<!-- END_TF_DOCS -->

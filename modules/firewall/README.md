# firewall

Etiquetas seguras (secure tags) para firewall: una llave con `purpose = "GCE_FIREWALL"` y sus valores (por defecto `web`, `app`, `db`, `admin`).

> **Pendiente (fase 4):** las políticas de firewall jerárquicas y de red que usen estas etiquetas.

- Nombre de la llave: `banorte-<entorno>-<dominio>-fw`.
- Con `network = "<proyecto>/<vpc>"` la etiqueta solo sirve en esa VPC; sin `network` sirve en todas las VPC de la organización (`organization = "auto"`).
- `network` (o su ausencia) **no se puede cambiar** después de crear la llave.
- Para asignar un valor a una VM se necesita `roles/resourcemanager.tagUser` sobre el valor y sobre la VM; el módulo no lo otorga.
- Quien aplica necesita `roles/resourcemanager.tagAdmin` sobre el recurso padre.
- Las etiquetas seguras son distintas de las etiquetas de recursos (`labels`) y de las etiquetas de red; estos recursos no admiten `labels`.

## Uso

```hcl
module "firewall" {
  source = "../../modules/firewall"

  parent      = "organizations/${var.org_id}"
  network     = "banorte-dev-net-host/banorte-dev-net-vpc"
  environment = "dev"
  domain      = "net"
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
| [google_tags_tag_key.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/tags_tag_key) | resource |
| [google_tags_tag_value.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/tags_tag_value) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_network"></a> [network](#input\_network) | Red VPC a la que se limita la etiqueta (<proyecto>/<vpc>). null la habilita para todas las VPC de la organización. No se puede cambiar después. | `string` | `null` | no |
| <a name="input_parent"></a> [parent](#input\_parent) | Recurso padre de la llave de etiqueta: organizations/<número> o projects/<id o número>. | `string` | n/a | yes |
| <a name="input_tag_values"></a> [tag\_values](#input\_tag\_values) | Valores de la etiqueta: nombre corto => descripción. | `map(string)` | <pre>{<br/>  "admin": "Hosts de administración.",<br/>  "app": "Servidores de aplicación.",<br/>  "db": "Bases de datos.",<br/>  "web": "Servidores web."<br/>}</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_tag_key_id"></a> [tag\_key\_id](#output\_tag\_key\_id) | ID de la llave de etiqueta (tagKeys/<número>). |
| <a name="output_tag_key_namespaced_name"></a> [tag\_key\_namespaced\_name](#output\_tag\_key\_namespaced\_name) | Nombre con espacio de nombres de la llave (<padre>/<nombre>). |
| <a name="output_tag_value_ids"></a> [tag\_value\_ids](#output\_tag\_value\_ids) | IDs de los valores (tagValues/<número>), por nombre corto. |
| <a name="output_tag_value_namespaced_names"></a> [tag\_value\_namespaced\_names](#output\_tag\_value\_namespaced\_names) | Nombres con espacio de nombres de los valores (<padre>/<llave>/<valor>), por nombre corto. |
<!-- END_TF_DOCS -->

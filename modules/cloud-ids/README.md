# cloud-ids

Cloud IDS para inspección de tráfico (opcional, costoso): un endpoint (`google_cloud_ids_endpoint`) y un espejo de paquetes (`google_compute_packet_mirroring`) que le envía el tráfico.

- **Apagado por defecto:** con `enable_cloud_ids = false` no se crea nada. Actívalo solo donde haga falta (prod).
- Nombres: `banorte-<entorno>-<dominio>-ids` y `banorte-<entorno>-<dominio>-ids-mirror`.
- El endpoint es zonal (`zone`, en `us-central1` o `us-east4`); el espejo toma la región de esa zona.
- Con `enable_cloud_ids = true` hay que indicar qué espejar: `mirrored_subnetworks`, `mirrored_instances` o `mirrored_tags`.
- La VPC necesita acceso privado a servicios (`servicenetworking`); el módulo no lo crea. Crear el endpoint tarda varios minutos.
- Ni el endpoint ni el espejo admiten `labels`, así que el módulo no las recibe.

## Uso

```hcl
module "cloud_ids" {
  source = "../../modules/cloud-ids"

  enable_cloud_ids     = true
  project_id           = "banorte-common-lab"
  environment          = "prod"
  network_id           = "projects/banorte-common-lab/global/networks/banorte-prod-net-vpc"
  mirrored_subnetworks = ["projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-prod-net-app-primary"]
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
| [google_cloud_ids_endpoint.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/cloud_ids_endpoint) | resource |
| [google_compute_packet_mirroring.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_packet_mirroring) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | `"net"` | no |
| <a name="input_enable_cloud_ids"></a> [enable\_cloud\_ids](#input\_enable\_cloud\_ids) | Crea el endpoint de Cloud IDS y el espejo de paquetes. Es costoso: por defecto false. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_mirror_cidr_ranges"></a> [mirror\_cidr\_ranges](#input\_mirror\_cidr\_ranges) | Solo se espeja el tráfico de o hacia estos CIDRs. Vacío = todo el tráfico. | `list(string)` | `[]` | no |
| <a name="input_mirror_direction"></a> [mirror\_direction](#input\_mirror\_direction) | Dirección del tráfico espejado: BOTH, INGRESS o EGRESS. | `string` | `"BOTH"` | no |
| <a name="input_mirrored_instances"></a> [mirrored\_instances](#input\_mirrored\_instances) | Self links de las VM cuyo tráfico se espeja. | `list(string)` | `[]` | no |
| <a name="input_mirrored_subnetworks"></a> [mirrored\_subnetworks](#input\_mirrored\_subnetworks) | Self links de las subredes cuyo tráfico se espeja. | `list(string)` | `[]` | no |
| <a name="input_mirrored_tags"></a> [mirrored\_tags](#input\_mirrored\_tags) | Etiquetas de red (network tags) de las VM cuyo tráfico se espeja. | `list(string)` | `[]` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | VPC que inspecciona el endpoint: projects/<proyecto>/global/networks/<vpc>. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde se crean el endpoint y el espejo de paquetes. | `string` | n/a | yes |
| <a name="input_severity"></a> [severity](#input\_severity) | Severidad mínima de las amenazas que se detectan. | `string` | `"MEDIUM"` | no |
| <a name="input_threat_exceptions"></a> [threat\_exceptions](#input\_threat\_exceptions) | IDs de amenazas que el endpoint ignora. | `list(string)` | `[]` | no |
| <a name="input_zone"></a> [zone](#input\_zone) | Zona del endpoint (el endpoint de Cloud IDS es zonal). La región del espejo de paquetes sale de ella. | `string` | `"us-central1-a"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoint_forwarding_rule"></a> [endpoint\_forwarding\_rule](#output\_endpoint\_forwarding\_rule) | Regla de reenvío del endpoint (colector del espejo); null si enable\_cloud\_ids = false. |
| <a name="output_endpoint_id"></a> [endpoint\_id](#output\_endpoint\_id) | ID del endpoint de Cloud IDS; null si enable\_cloud\_ids = false. |
| <a name="output_packet_mirroring_id"></a> [packet\_mirroring\_id](#output\_packet\_mirroring\_id) | ID del espejo de paquetes; null si enable\_cloud\_ids = false. |
<!-- END_TF_DOCS -->
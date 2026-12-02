# network-hub

VPC hub central compartida con subredes y conectividad hacia los spokes.

Los Cloud Routers del hub llevan ASN BGP (`bgp_asn`, por defecto 64514), necesario para las sesiones de `hybrid-connectivity`. Debe ser distinto del ASN del datacenter (`peer_asn`; 64513 en `onprem-sim`).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.16.0 |
| <a name="requirement_google"></a> [google](#requirement\_google) | ~> 8.10 |
| <a name="requirement_google-beta"></a> [google-beta](#requirement\_google-beta) | ~> 8.10 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_google"></a> [google](#provider\_google) | 8.12.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [google_compute_network.hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network) | resource |
| [google_compute_route.restricted_apis](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_route) | resource |
| [google_compute_router.hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router) | resource |
| [google_compute_subnetwork.hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_network_connectivity_hub.hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/network_connectivity_hub) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_bgp_asn"></a> [bgp\_asn](#input\_bgp\_asn) | ASN BGP de los Cloud Routers del hub. Solo ASN privados (64512-65534 o 4200000000-4294967294); debe ser distinto al del datacenter. | `number` | `64514` | no |
| <a name="input_connectivity_mode"></a> [connectivity\_mode](#input\_connectivity\_mode) | Modo de conectividad entre hub y spokes: 'ncc' o 'peering'. | `string` | `"ncc"` | no |
| <a name="input_dr_region"></a> [dr\_region](#input\_dr\_region) | Región de DR (us-east4). | `string` | `"us-east4"` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Nombre del entorno (siempre 'hub'). | `string` | `"hub"` | no |
| <a name="input_hub_cidr_dr"></a> [hub\_cidr\_dr](#input\_hub\_cidr\_dr) | CIDR de la subred hub en la región DR (ej. 10.0.1.0/24). | `string` | n/a | yes |
| <a name="input_hub_cidr_primary"></a> [hub\_cidr\_primary](#input\_hub\_cidr\_primary) | CIDR de la subred hub en la región primaria (ej. 10.0.0.0/24). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas adicionales a aplicar a todos los recursos. | `map(string)` | `{}` | no |
| <a name="input_primary_region"></a> [primary\_region](#input\_primary\_region) | Región primaria (us-central1). | `string` | `"us-central1"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vive la VPC hub. | `string` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_ncc_hub_id"></a> [ncc\_hub\_id](#output\_ncc\_hub\_id) | ID del hub NCC (vacío si connectivity\_mode != 'ncc'). |
| <a name="output_network_id"></a> [network\_id](#output\_network\_id) | ID de la VPC hub. |
| <a name="output_network_self_link"></a> [network\_self\_link](#output\_network\_self\_link) | Self-link de la VPC hub. |
| <a name="output_router_ids"></a> [router\_ids](#output\_router\_ids) | Map de IDs de Cloud Router por región. |
<!-- END_TF_DOCS -->
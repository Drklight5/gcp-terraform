# network-spoke

VPC spoke por entorno conectada al hub.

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
| <a name="provider_google-beta"></a> [google-beta](#provider\_google-beta) | 8.12.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [google-beta_google_compute_global_address.managed_services](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_compute_global_address) | resource |
| [google-beta_google_service_networking_connection.managed_services](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_service_networking_connection) | resource |
| [google_compute_network.spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network) | resource |
| [google_compute_network_peering.hub_to_spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_peering) | resource |
| [google_compute_network_peering.spoke_to_hub](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_peering) | resource |
| [google_compute_route.internet_egress](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_route) | resource |
| [google_compute_route.restricted_apis](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_route) | resource |
| [google_compute_router.spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router) | resource |
| [google_compute_router_nat.spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_nat) | resource |
| [google_compute_shared_vpc_host_project.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_shared_vpc_host_project) | resource |
| [google_compute_subnetwork.app](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_compute_subnetwork.dr](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_compute_subnetwork.gke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_subnetwork) | resource |
| [google_network_connectivity_spoke.hub_spoke](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/network_connectivity_spoke) | resource |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_connectivity_mode"></a> [connectivity\_mode](#input\_connectivity\_mode) | Modo de conectividad con el hub: 'ncc' o 'peering'. | `string` | `"ncc"` | no |
| <a name="input_dr_region"></a> [dr\_region](#input\_dr\_region) | Región de DR. | `string` | `"us-east4"` | no |
| <a name="input_enable_internet_egress"></a> [enable\_internet\_egress](#input\_enable\_internet\_egress) | Crear ruta 0.0.0.0/0 hacia default-internet-gateway para que Cloud NAT pueda interceptar el tráfico de salida. | `bool` | `true` | no |
| <a name="input_enable_shared_vpc_host"></a> [enable\_shared\_vpc\_host](#input\_enable\_shared\_vpc\_host) | Habilitar este proyecto como host de Shared VPC. Por defecto false: hoy todo vive en un solo proyecto. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_hub_ncc_hub_id"></a> [hub\_ncc\_hub\_id](#input\_hub\_ncc\_hub\_id) | ID del hub NCC (requerido para connectivity\_mode = 'ncc'). | `string` | `""` | no |
| <a name="input_hub_network_self_link"></a> [hub\_network\_self\_link](#input\_hub\_network\_self\_link) | Self-link de la VPC hub (requerido para connectivity\_mode = 'peering'). | `string` | `""` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas adicionales. | `map(string)` | `{}` | no |
| <a name="input_nat_min_ports_per_vm"></a> [nat\_min\_ports\_per\_vm](#input\_nat\_min\_ports\_per\_vm) | Puertos mínimos por VM para Cloud NAT. | `number` | `64` | no |
| <a name="input_onprem_cidrs"></a> [onprem\_cidrs](#input\_onprem\_cidrs) | CIDRs on-premises. Ningún CIDR de subnet\_cidrs debe solaparse con estos. | `list(string)` | `[]` | no |
| <a name="input_primary_region"></a> [primary\_region](#input\_primary\_region) | Región primaria. | `string` | `"us-central1"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vive esta VPC spoke. | `string` | n/a | yes |
| <a name="input_subnet_cidrs"></a> [subnet\_cidrs](#input\_subnet\_cidrs) | CIDRs de la red spoke: primary (subred app), gke\_nodes (subred GKE con rangos secundarios gke\_pods/gke\_services), managed\_services (reserva de peering VPC para Cloud SQL/Memorystore), dr (subred DR opcional). | <pre>object({<br/>    primary          = string<br/>    dr               = optional(string)<br/>    gke_pods         = string<br/>    gke_services     = string<br/>    gke_nodes        = string<br/>    managed_services = string<br/>  })</pre> | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_gke_secondary_ranges"></a> [gke\_secondary\_ranges](#output\_gke\_secondary\_ranges) | Nombres de los rangos secundarios de GKE para pods y servicios. |
| <a name="output_network_id"></a> [network\_id](#output\_network\_id) | ID de la VPC spoke. |
| <a name="output_network_self_link"></a> [network\_self\_link](#output\_network\_self\_link) | Self-link de la VPC spoke. |
| <a name="output_subnets"></a> [subnets](#output\_subnets) | Map de subredes por clave: app, gke y, si hay DR, dr. |
<!-- END_TF_DOCS -->
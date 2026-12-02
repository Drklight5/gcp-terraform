# hybrid-connectivity

HA VPN y BGP hacia el datacenter sobre un Cloud Router que ya existe (el que crea `network-hub`).

- Gateway HA VPN, dos túneles y una sesión BGP por túnel. El peer es un gateway HA VPN de GCP (`peer_gcp_gateway`) o un gateway externo con una o dos IPs (`peer_external_ips`).
- Las sesiones BGP anuncian en modo `CUSTOM`: los rangos de GCP (`gcp_ranges`), `35.199.192.0/19` (origen de las consultas de Cloud DNS) y `199.36.153.4/30` (`restricted.googleapis.com`).
- **Secreto:** `shared_secret_id` es el ID del secreto en Secret Manager. El submódulo `modules/secret` lo lee como recurso efímero y los túneles lo reciben en `shared_secret_wo`, así que el valor no queda en el estado ni en el plan. Para rotarlo, carga una versión nueva del secreto y sube `shared_secret_version`.
- **NCC:** con `connectivity_mode = "ncc"` los túneles se registran como radio híbrido en el grupo `center` del hub.

## Grupos de la topología STAR

El hub de NCC (`network-hub`) usa `preset_topology = "STAR"`, con dos grupos, cada uno con su propia tabla de rutas:

| Grupo | Qué va ahí | Qué alcanza |
| --- | --- | --- |
| `center` | VPC hub y radio híbrido (VPN) | Radios de `center` y de `edge` |
| `edge` | Radios VPC de dev, qa y prod (`network-spoke`) | Solo radios de `center`; nunca otro `edge` |

Las rutas de un radio de `center` se propagan a las tablas `center` y `edge`; las de un radio de `edge`, solo a `center`. Por eso el radio híbrido va en `center`: las rutas de on-premises que aprende por BGP llegan a los radios VPC de `edge`, y dev, qa y prod siguen sin verse entre sí. En `edge` solo llegarían a `center`.

Con `site_to_site_data_transfer` activo, un radio híbrido debe estar en `center`. Aquí queda apagado (`ncc_site_to_site_data_transfer = false`): no se necesita para llegar a los radios VPC.

Fuentes: [Preset connectivity topologies](https://docs.cloud.google.com/network-connectivity/docs/network-connectivity-center/concepts/connectivity-topologies) y [Hub administration overview](https://docs.cloud.google.com/network-connectivity/docs/network-connectivity-center/concepts/vpc-hub-admin).

## Requisitos para aplicar

- El Cloud Router debe tener ASN (`bgp_asn` de `network-hub`, 64514 por defecto) y `peer_asn` debe ser otro: son dos sistemas autónomos.
- El secreto debe tener al menos una versión (el contenedor lo crea 2-security; el valor se carga a mano).
- El peer necesita las IPs del gateway (`gateway_ip_addresses`) y la misma llave.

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
| [google_compute_external_vpn_gateway.peer](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_external_vpn_gateway) | resource |
| [google_compute_ha_vpn_gateway.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_ha_vpn_gateway) | resource |
| [google_compute_router_interface.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_interface) | resource |
| [google_compute_router_peer.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_router_peer) | resource |
| [google_compute_vpn_tunnel.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_vpn_tunnel) | resource |
| [google_network_connectivity_spoke.hybrid](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/network_connectivity_spoke) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bgp_link_cidrs"></a> [bgp\_link\_cidrs](#input\_bgp\_link\_cidrs) | Dos /30 link-local (169.254.0.0/16), uno por túnel. Cloud Router toma la primera IP y el datacenter la segunda. | `list(string)` | <pre>[<br/>  "169.254.0.0/30",<br/>  "169.254.1.0/30"<br/>]</pre> | no |
| <a name="input_connectivity_mode"></a> [connectivity\_mode](#input\_connectivity\_mode) | Modo de conectividad entre hub y spokes: 'ncc' o 'peering'. Con 'ncc' los túneles se registran como radio híbrido. | `string` | `"ncc"` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Nombre del entorno que forma los nombres de los recursos (siempre 'hub'). | `string` | `"hub"` | no |
| <a name="input_gcp_ranges"></a> [gcp\_ranges](#input\_gcp\_ranges) | Rangos de GCP (hub y spokes) que el Cloud Router anuncia al datacenter. Se suman 35.199.192.0/19 (DNS) y 199.36.153.4/30 (restricted.googleapis.com). | `list(string)` | n/a | yes |
| <a name="input_ike_version"></a> [ike\_version](#input\_ike\_version) | Versión de IKE de los túneles. | `number` | `2` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas adicionales a aplicar a todos los recursos. | `map(string)` | `{}` | no |
| <a name="input_ncc_hub_id"></a> [ncc\_hub\_id](#input\_ncc\_hub\_id) | ID del hub NCC (salida ncc\_hub\_id de network-hub). Obligatorio con connectivity\_mode = 'ncc'. | `string` | `""` | no |
| <a name="input_ncc_site_to_site_data_transfer"></a> [ncc\_site\_to\_site\_data\_transfer](#input\_ncc\_site\_to\_site\_data\_transfer) | Permite que NCC transite tráfico entre sitios on-premises a través del radio híbrido. No se necesita para llegar a los radios VPC. | `bool` | `false` | no |
| <a name="input_network"></a> [network](#input\_network) | ID o self-link de la VPC donde se crea el gateway HA VPN (salida network\_id de network-hub). | `string` | n/a | yes |
| <a name="input_peer_asn"></a> [peer\_asn](#input\_peer\_asn) | ASN BGP del datacenter. | `number` | n/a | yes |
| <a name="input_peer_external_ips"></a> [peer\_external\_ips](#input\_peer\_external\_ips) | IPs públicas del gateway del datacenter: una (SINGLE\_IP\_INTERNALLY\_REDUNDANT) o dos (TWO\_IPS\_REDUNDANCY). Excluyente con peer\_gcp\_gateway. | `list(string)` | `[]` | no |
| <a name="input_peer_gcp_gateway"></a> [peer\_gcp\_gateway](#input\_peer\_gcp\_gateway) | Self-link del gateway HA VPN del otro lado, cuando es de GCP (por ejemplo el on-premises simulado). Excluyente con peer\_external\_ips. | `string` | `null` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde vive la VPC hub. | `string` | n/a | yes |
| <a name="input_router_id"></a> [router\_id](#input\_router\_id) | ID del Cloud Router que ya existe (projects/<p>/regions/<r>/routers/<n>), por ejemplo router\_ids["primary"] de network-hub. De él salen la región y el nombre. | `string` | n/a | yes |
| <a name="input_shared_secret_id"></a> [shared\_secret\_id](#input\_shared\_secret\_id) | ID del secreto de Secret Manager con la llave precompartida (projects/<p>/secrets/<n>), por ejemplo secret\_ids["vpn-shared-secret"] de 2-security. El secreto debe tener al menos una versión. | `string` | n/a | yes |
| <a name="input_shared_secret_version"></a> [shared\_secret\_version](#input\_shared\_secret\_version) | Versión de la llave para los túneles. Súbela para rotar el secreto: el atributo es de solo escritura y Terraform no detecta el cambio de valor por sí mismo. | `number` | `1` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_advertised_ranges"></a> [advertised\_ranges](#output\_advertised\_ranges) | Rangos que Cloud Router anuncia al datacenter. |
| <a name="output_bgp_sessions"></a> [bgp\_sessions](#output\_bgp\_sessions) | IPs BGP de cada sesión: la de Cloud Router y la del datacenter. |
| <a name="output_gateway_id"></a> [gateway\_id](#output\_gateway\_id) | ID del gateway HA VPN. |
| <a name="output_gateway_ip_addresses"></a> [gateway\_ip\_addresses](#output\_gateway\_ip\_addresses) | IPs públicas de las dos interfaces del gateway, para configurar el datacenter. |
| <a name="output_gateway_self_link"></a> [gateway\_self\_link](#output\_gateway\_self\_link) | Self-link del gateway HA VPN (peer\_gcp\_gateway del otro lado si es de GCP). |
| <a name="output_ncc_spoke_group"></a> [ncc\_spoke\_group](#output\_ncc\_spoke\_group) | Grupo de la topología STAR del radio híbrido (vacío si connectivity\_mode != 'ncc'). |
| <a name="output_ncc_spoke_id"></a> [ncc\_spoke\_id](#output\_ncc\_spoke\_id) | ID del radio híbrido de NCC (vacío si connectivity\_mode != 'ncc'). |
| <a name="output_tunnel_names"></a> [tunnel\_names](#output\_tunnel\_names) | Nombres de los dos túneles. |
<!-- END_TF_DOCS -->

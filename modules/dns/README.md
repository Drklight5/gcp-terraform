# dns

Zonas de Cloud DNS privadas, de reenvío y de peering para el hub y los entornos.

| Zona | Dominio | Vive en | Para qué |
| --- | --- | --- | --- |
| `banorte-<env>-dns-private` | `<env>.banorte.internal.` (dev, qa, prod) | VPC del entorno | Nombres internos de cada entorno |
| `banorte-hub-dns-fwd-corp-local` | `corp.local.` | VPC hub | Reenvío al DNS on-premises (`onprem_dns_ip`), por las rutas de la VPN |
| `banorte-hub-dns-googleapis` | `googleapis.com.` | VPC hub | `*.googleapis.com` → `restricted.googleapis.com` → `199.36.153.4/30` |
| `banorte-hub-dns-gcr-io`, `banorte-hub-dns-pkg-dev` | `gcr.io.` y `pkg.dev.` | VPC hub | Registros de contenedores (gke.gcr.io, Artifact Registry) → `restricted.googleapis.com`. Sin ellas los nodos de GKE no bajan sus imágenes: la política de red solo deja salir a `199.36.153.4/30` |
| `banorte-<env>-dns-peer-<dominio>` | `corp.local.`, `googleapis.com.`, `gcr.io.` y `pkg.dev.` | VPC del entorno | Cada entorno consulta al hub, que resuelve esos dominios |

Los entornos no tienen zonas de reenvío ni de `googleapis.com` propias: las consultas pasan por peering al hub, así el reenvío a on-premises y las IPs de `restricted.googleapis.com` se administran en un solo lugar.

El reenvío necesita que on-premises anuncie la ruta de vuelta a `35.199.192.0/19` (origen de las consultas de Cloud DNS); `hybrid-connectivity` ya anuncia ese rango.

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
| [google_dns_managed_zone.env](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_managed_zone.googleapis](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_managed_zone.onprem_forwarding](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_managed_zone.peering](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_managed_zone) | resource |
| [google_dns_record_set.googleapis_wildcard](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_record_set) | resource |
| [google_dns_record_set.restricted_a](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/dns_record_set) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_env_network_ids"></a> [env\_network\_ids](#input\_env\_network\_ids) | ID o self-link de la VPC de cada entorno, por nombre (dev, qa, prod). Puede estar vacío mientras los entornos no existan: solo se crean las zonas del hub. | `map(string)` | `{}` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Nombre del entorno que forma los nombres de las zonas del hub (siempre 'hub'). | `string` | `"hub"` | no |
| <a name="input_hub_network_id"></a> [hub\_network\_id](#input\_hub\_network\_id) | ID o self-link de la VPC hub (salida network\_id de network-hub). Aloja la zona de reenvío y la de googleapis.com. | `string` | n/a | yes |
| <a name="input_internal_domain"></a> [internal\_domain](#input\_internal\_domain) | Dominio interno; cada entorno recibe <entorno>.<dominio>. | `string` | `"banorte.internal"` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas adicionales a aplicar a todas las zonas. | `map(string)` | `{}` | no |
| <a name="input_onprem_dns_ip"></a> [onprem\_dns\_ip](#input\_onprem\_dns\_ip) | IP del servidor DNS on-premises al que se reenvía onprem\_domain. | `string` | n/a | yes |
| <a name="input_onprem_domain"></a> [onprem\_domain](#input\_onprem\_domain) | Dominio del datacenter que se reenvía al DNS on-premises, sin punto final. | `string` | `"corp.local"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crean las zonas. | `string` | n/a | yes |
| <a name="input_restricted_googleapis_ips"></a> [restricted\_googleapis\_ips](#input\_restricted\_googleapis\_ips) | IPs de restricted.googleapis.com (rango 199.36.153.4/30). | `list(string)` | <pre>[<br/>  "199.36.153.4",<br/>  "199.36.153.5",<br/>  "199.36.153.6",<br/>  "199.36.153.7"<br/>]</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_env_zone_dns_names"></a> [env\_zone\_dns\_names](#output\_env\_zone\_dns\_names) | Dominio de la zona privada de cada entorno. |
| <a name="output_env_zone_names"></a> [env\_zone\_names](#output\_env\_zone\_names) | Nombre de la zona privada de cada entorno. |
| <a name="output_forwarding_zone_name"></a> [forwarding\_zone\_name](#output\_forwarding\_zone\_name) | Nombre de la zona de reenvío hacia el DNS on-premises. |
| <a name="output_googleapis_zone_name"></a> [googleapis\_zone\_name](#output\_googleapis\_zone\_name) | Nombre de la zona privada de googleapis.com. |
| <a name="output_peering_zone_names"></a> [peering\_zone\_names](#output\_peering\_zone\_names) | Nombre de las zonas de peering hacia el hub, por <entorno>/<dominio>. |
<!-- END_TF_DOCS -->

# firewall

Etiquetas seguras (secure tags) para firewall: una llave con `purpose = "GCE_FIREWALL"` y sus valores (por defecto `web`, `app`, `db`, `admin`).

Opcionalmente (`enable_hierarchical_policy`, `enable_network_policy`, ambas `false` por defecto) crea además las políticas de firewall que usan estas etiquetas. Sin activarlas, el módulo solo crea las etiquetas, como lo usa 1-org.

- Nombre de la llave: `banorte-<entorno>-<dominio>-fw`.
- Con `existing_tag_value_ids` (por ejemplo `tag_value_ids` de 1-org) el módulo **no crea** la llave ni los valores: las políticas usan esos IDs. Así lo usan el hub y los entornos de 3-networks; `tag_key_id` y `tag_key_namespaced_name` salen `null`. La llave pasó a tener `count` (con un `moved`), así que 1-org no la recrea.
- Con `network = "<proyecto>/<vpc>"` la etiqueta solo sirve en esa VPC; sin `network` sirve en todas las VPC de la organización (`organization = "auto"`).
- `network` (o su ausencia) **no se puede cambiar** después de crear la llave.
- Para asignar un valor a una VM se necesita `roles/resourcemanager.tagUser` sobre el valor y sobre la VM; el módulo no lo otorga.
- Quien aplica necesita `roles/resourcemanager.tagAdmin` sobre el recurso padre.
- Las etiquetas seguras son distintas de las etiquetas de recursos (`labels`) y de las etiquetas de red; estos recursos no admiten `labels`.

## Políticas

**Jerárquica** (`enable_hierarchical_policy`): `banorte-<entorno>-<dominio>-org-fwp`, asociada a la organización. Solo entrada, con logs en todas las reglas.

| Prioridad | Regla | Acción |
| --- | --- | --- |
| 1000 | Health checks de Google (`35.191.0.0/16`, `130.211.0.0/22`) por `health_check_ports` | allow |
| 1100 | IAP (`35.235.240.0/20`) por 22 y 3389, hacia `iap_target_tags` (vacío = todas las VM) | allow |
| 1200 | `onprem_cidrs` (por defecto `192.168.0.0/16`) hacia `onprem_allowed_tags` por `onprem_allowed_ports`; solo si hay etiquetas | allow |
| 65000 | Todo lo demás | `hierarchical_default_action` (por defecto deny) |

- Requiere `parent = "organizations/<número>"` y `network = null`: las etiquetas de una sola VPC no sirven en políticas jerárquicas.
- Una regla allow o deny jerárquica termina la evaluación. Con la regla final en `deny`, **la política de red de la VPC no puede permitir entrada**; para que sus reglas por etiqueta apliquen, usa `hierarchical_default_action = "goto_next"`.

**De red** (`enable_network_policy`, con `project_id` y `network_id`): `banorte-<entorno>-<dominio>-vpc-fwp`, asociada a la VPC, con logs en todas las reglas.

| Prioridad | Regla | Acción |
| --- | --- | --- |
| 1000–58999 | `network_rules`: reglas por etiqueta segura (`source_tags` y `target_tags` son claves de `tag_values`) | allow o deny |
| 59000 | Salida a `internal_cidrs` (por defecto RFC 1918; vacío = sin regla) | allow |
| 59200 | Salida TCP 443 a `google_apis_cidrs` (por defecto `199.36.153.4/30`, restricted.googleapis.com; vacío = sin regla) | allow |
| 59500 | Salida a `egress_allowed_fqdns` por `egress_allowed_ports`; solo si hay FQDN | allow |
| 65000 | Resto de la salida | deny |

- En salida (`EGRESS`) las etiquetas solo pueden ser de destino de la regla (`target_tags`, las VM que salen); el destino se indica con `ip_ranges`.
- La política jerárquica y la de red no admiten `labels`, así que el módulo no las recibe.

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

Con las dos políticas (ver `examples/policies`):

```hcl
module "firewall" {
  source = "../../modules/firewall"

  parent      = "organizations/${var.org_id}"
  environment = "dev"
  domain      = "net"

  enable_hierarchical_policy  = true
  hierarchical_default_action = "goto_next"
  onprem_allowed_tags         = ["web", "admin"]

  enable_network_policy = true
  project_id            = "banorte-common-lab"
  network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  network_rules = {
    web-a-app = { priority = 1000, source_tags = ["web"], target_tags = ["app"], ports = ["8080"] }
  }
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
| [google_compute_firewall_policy.hierarchical](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy) | resource |
| [google_compute_firewall_policy_association.hierarchical](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy_association) | resource |
| [google_compute_firewall_policy_rule.hierarchical](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_firewall_policy_rule) | resource |
| [google_compute_network_firewall_policy.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy) | resource |
| [google_compute_network_firewall_policy_association.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy_association) | resource |
| [google_compute_network_firewall_policy_rule.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_network_firewall_policy_rule) | resource |
| [google_tags_tag_key.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/tags_tag_key) | resource |
| [google_tags_tag_value.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/tags_tag_value) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_egress_allowed_fqdns"></a> [egress\_allowed\_fqdns](#input\_egress\_allowed\_fqdns) | FQDN exactos a los que la política de red permite salida (sin ellos no se crea la regla egress-allow-fqdns). No admite comodines: Google Cloud rechaza '*' en dest\_fqdns; las APIs de Google salen por google\_apis\_cidrs. Cualquier otra salida se niega. | `list(string)` | `[]` | no |
| <a name="input_egress_allowed_ports"></a> [egress\_allowed\_ports](#input\_egress\_allowed\_ports) | Puertos TCP permitidos hacia egress\_allowed\_fqdns. | `list(string)` | <pre>[<br/>  "443"<br/>]</pre> | no |
| <a name="input_enable_hierarchical_policy"></a> [enable\_hierarchical\_policy](#input\_enable\_hierarchical\_policy) | Crea la política de firewall jerárquica y la asocia a la organización. Requiere parent = organizations/<número> y una llave de etiqueta de toda la organización (network = null). | `bool` | `false` | no |
| <a name="input_enable_network_policy"></a> [enable\_network\_policy](#input\_enable\_network\_policy) | Crea la política de firewall de red de la VPC, sus reglas y su asociación. Requiere project\_id y network\_id. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod, common (recursos compartidos) o bootstrap (etapa 0). | `string` | n/a | yes |
| <a name="input_existing_tag_value_ids"></a> [existing\_tag\_value\_ids](#input\_existing\_tag\_value\_ids) | IDs de valores de etiqueta que ya existen (tagValues/<número>), por nombre corto: por ejemplo tag\_value\_ids de 1-org. Con valor, el módulo no crea la llave ni los valores y las políticas usan estos IDs. null = los crea. | `map(string)` | `null` | no |
| <a name="input_google_apis_cidrs"></a> [google\_apis\_cidrs](#input\_google\_apis\_cidrs) | CIDRs de las APIs de Google a los que la política de red permite salida por 443 (Private Google Access). Por defecto restricted.googleapis.com (199.36.153.4/30). Vacío = no se crea la regla y la negación final bloquea las APIs. | `list(string)` | <pre>[<br/>  "199.36.153.4/30"<br/>]</pre> | no |
| <a name="input_health_check_ports"></a> [health\_check\_ports](#input\_health\_check\_ports) | Puertos TCP que pueden consultar los health checks de Google (35.191.0.0/16 y 130.211.0.0/22). | `list(string)` | <pre>[<br/>  "80",<br/>  "443"<br/>]</pre> | no |
| <a name="input_hierarchical_default_action"></a> [hierarchical\_default\_action](#input\_hierarchical\_default\_action) | Acción de la regla final de entrada de la política jerárquica: deny (por defecto) o goto\_next. Con deny, ninguna regla de la política de red de la VPC puede permitir la entrada; usa goto\_next para delegarla. | `string` | `"deny"` | no |
| <a name="input_iap_target_tags"></a> [iap\_target\_tags](#input\_iap\_target\_tags) | Valores de tag\_values a los que Identity-Aware Proxy puede administrar por SSH (22) y RDP (3389). Vacío = todas las VM de la organización. | `list(string)` | `[]` | no |
| <a name="input_internal_cidrs"></a> [internal\_cidrs](#input\_internal\_cidrs) | CIDRs internos (VPC y on-premises) a los que se permite salida antes de la regla que niega el resto. Por defecto, RFC 1918. Vacío = no se crea la regla. | `list(string)` | <pre>[<br/>  "10.0.0.0/8",<br/>  "172.16.0.0/12",<br/>  "192.168.0.0/16"<br/>]</pre> | no |
| <a name="input_network"></a> [network](#input\_network) | Red VPC a la que se limita la etiqueta (<proyecto>/<vpc>). null la habilita para todas las VPC de la organización. No se puede cambiar después. | `string` | `null` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | VPC a la que se asocia la política de red: projects/<proyecto>/global/networks/<vpc>. Solo se usa con enable\_network\_policy. | `string` | `null` | no |
| <a name="input_network_rules"></a> [network\_rules](#input\_network\_rules) | Reglas de la política de red por etiqueta segura, por nombre. Prioridad entre 1000 y 58999.<br/>INGRESS: origen = source\_tags y/o ip\_ranges. EGRESS: destino = ip\_ranges (las etiquetas no sirven como destino).<br/>target\_tags son valores de tag\_values; vacío = todas las VM de la VPC. | <pre>map(object({<br/>    description = optional(string, "")<br/>    direction   = optional(string, "INGRESS")<br/>    action      = optional(string, "allow")<br/>    priority    = number<br/>    source_tags = optional(list(string), [])<br/>    target_tags = optional(list(string), [])<br/>    ip_ranges   = optional(list(string), [])<br/>    protocol    = optional(string, "tcp")<br/>    ports       = optional(list(string), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_onprem_allowed_ports"></a> [onprem\_allowed\_ports](#input\_onprem\_allowed\_ports) | Puertos TCP permitidos desde onprem\_cidrs hacia onprem\_allowed\_tags. | `list(string)` | <pre>[<br/>  "80",<br/>  "443"<br/>]</pre> | no |
| <a name="input_onprem_allowed_tags"></a> [onprem\_allowed\_tags](#input\_onprem\_allowed\_tags) | Valores de tag\_values que reciben tráfico desde onprem\_cidrs. Vacío = no se crea la regla. | `list(string)` | `[]` | no |
| <a name="input_onprem_cidrs"></a> [onprem\_cidrs](#input\_onprem\_cidrs) | CIDRs on-premises que pueden llegar a onprem\_allowed\_tags. | `list(string)` | <pre>[<br/>  "192.168.0.0/16"<br/>]</pre> | no |
| <a name="input_parent"></a> [parent](#input\_parent) | Recurso padre de la llave de etiqueta: organizations/<número> o projects/<id o número>. | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto de la VPC donde vive la política de red. Solo se usa con enable\_network\_policy. | `string` | `null` | no |
| <a name="input_tag_values"></a> [tag\_values](#input\_tag\_values) | Valores de la etiqueta: nombre corto => descripción. | `map(string)` | <pre>{<br/>  "admin": "Hosts de administración.",<br/>  "app": "Servidores de aplicación.",<br/>  "db": "Bases de datos.",<br/>  "web": "Servidores web."<br/>}</pre> | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_hierarchical_policy_id"></a> [hierarchical\_policy\_id](#output\_hierarchical\_policy\_id) | ID de la política jerárquica (organizations/<número>/firewallPolicies/<id>); null si enable\_hierarchical\_policy = false. |
| <a name="output_network_policy_id"></a> [network\_policy\_id](#output\_network\_policy\_id) | ID de la política de red de la VPC; null si enable\_network\_policy = false. |
| <a name="output_tag_key_id"></a> [tag\_key\_id](#output\_tag\_key\_id) | ID de la llave de etiqueta (tagKeys/<número>); null si se usan existing\_tag\_value\_ids. |
| <a name="output_tag_key_namespaced_name"></a> [tag\_key\_namespaced\_name](#output\_tag\_key\_namespaced\_name) | Nombre con espacio de nombres de la llave (<padre>/<nombre>); null si se usan existing\_tag\_value\_ids. |
| <a name="output_tag_value_ids"></a> [tag\_value\_ids](#output\_tag\_value\_ids) | IDs de los valores (tagValues/<número>), por nombre corto: los creados o los de existing\_tag\_value\_ids. |
| <a name="output_tag_value_namespaced_names"></a> [tag\_value\_namespaced\_names](#output\_tag\_value\_namespaced\_names) | Nombres con espacio de nombres de los valores (<padre>/<llave>/<valor>), por nombre corto; vacío si se usan existing\_tag\_value\_ids. |
<!-- END_TF_DOCS -->

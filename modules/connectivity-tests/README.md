# connectivity-tests

Pruebas de conectividad de Network Intelligence Center (`google_network_management_connectivity_test`), una por entrada de `connectivity_tests`: origen, destino, puerto y resultado esperado.

- Nombre: `banorte-<entorno>-<dominio>-ct-<clave>`.
- Origen: `instance` o `ip_address` (con `network`). Destino: `instance`, `ip_address` o `fqdn`. Protocolo `TCP` (por defecto), `UDP` o `ICMP` (sin puerto).
- Cada prueba lleva las cinco etiquetas obligatorias (`env`, `app`, `owner`, `cost_center`, `managed_by`); `labels` exige las cuatro primeras y fuerza `managed_by = "terraform"`.
- **Terraform no verifica `expected_result`**: el proveedor no expone el resultado del análisis. Se guarda en la etiqueta `expected_result` y en la salida `expected_results` para compararlo con `gcloud network-management connectivity-tests describe <nombre>` (la salida `test_names` da los nombres).
- Una prueba cuenta la configuración vigente, no tráfico real: se analiza al crearla y cada vez que cambia.

## Uso

```hcl
module "connectivity_tests" {
  source = "../../modules/connectivity-tests"

  project_id  = "banorte-common-lab"
  environment = "prod"
  connectivity_tests = {
    prod-a-onprem = {
      port            = 443
      source          = { instance = "projects/banorte-common-lab/zones/us-central1-a/instances/banorte-prod-app-vm" }
      destination     = { ip_address = "192.168.0.10", network = "projects/banorte-common-lab/global/networks/banorte-onprem-sim-vpc" }
      expected_result = "REACHABLE"
    }
  }
  labels = { env = "prod", app = "landing-zone", owner = "equipo-redes", cost_center = "0000" }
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
| [google_network_management_connectivity_test.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/network_management_connectivity_test) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_connectivity_tests"></a> [connectivity\_tests](#input\_connectivity\_tests) | Pruebas de conectividad, por nombre. Cada una tiene origen, destino, puerto y resultado esperado.<br/>source: instance (projects/<p>/zones/<z>/instances/<vm>) o ip\_address (con network). destination: instance, ip\_address o fqdn.<br/>network: projects/<p>/global/networks/<vpc>. expected\_result: REACHABLE, UNREACHABLE, AMBIGUOUS o UNDETERMINED. | <pre>map(object({<br/>    description = optional(string, "")<br/>    protocol    = optional(string, "TCP")<br/>    port        = optional(number)<br/>    source = object({<br/>      instance   = optional(string)<br/>      ip_address = optional(string)<br/>      network    = optional(string)<br/>      project_id = optional(string)<br/>    })<br/>    destination = object({<br/>      instance   = optional(string)<br/>      ip_address = optional(string)<br/>      fqdn       = optional(string)<br/>      network    = optional(string)<br/>      project_id = optional(string)<br/>    })<br/>    expected_result = optional(string, "REACHABLE")<br/>  }))</pre> | `{}` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | `"net"` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa, prod o common (pruebas entre entornos y on-premises). | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: env, app, owner, cost\_center. managed\_by se fuerza a terraform. | `map(string)` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | Proyecto donde se crean las pruebas de conectividad. | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_expected_results"></a> [expected\_results](#output\_expected\_results) | Resultado esperado de cada prueba, por nombre. Terraform no lo verifica: compáralo con el resultado de la API. |
| <a name="output_test_ids"></a> [test\_ids](#output\_test\_ids) | IDs de las pruebas de conectividad, por nombre. |
| <a name="output_test_names"></a> [test\_names](#output\_test\_names) | Nombres completos de las pruebas (para gcloud network-management connectivity-tests describe), por nombre. |
<!-- END_TF_DOCS -->
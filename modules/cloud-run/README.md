# cloud-run

Servicio de Cloud Run v2 con ingreso interno, salida por Direct VPC egress, CMEK y un NEG serverless para el balanceador.

- `ingress` solo admite `INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER` (por defecto) o `INGRESS_TRAFFIC_INTERNAL_ONLY`.
- Salida por la VPC (`vpc_access.network_interfaces`) con red y subred como **IDs completos**; sirve con Shared VPC.
- CMEK (`kms_key_id`) y cuenta de servicio propia (`service_account_email`).
- Por defecto escala de 0 a 1 instancia, 1 CPU y 512Mi.
- Secretos como variables de entorno desde Secret Manager (`secret_env`); nunca en claro.
- `neg_id` es el backend serverless del balanceador de la etapa 5.
- `deletion_protection` por variable (`true` por defecto).

> El agente de servicio de Cloud Run (`service-<número>@serverless-robot-prod.iam.gserviceaccount.com`) necesita `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre la llave, y la cuenta de servicio del servicio necesita `roles/secretmanager.secretAccessor` sobre cada secreto. Esos permisos los otorgan las etapas 4-projects y 5-workloads.

## Uso

```hcl
module "run" {
  source = "../../modules/cloud-run"

  project_id  = "banorte-common-lab-app"
  environment = "dev"
  image       = "us-docker.pkg.dev/<proyecto>/<repo>/app:1.0.0"

  service_account_email = "run@banorte-common-lab-app.iam.gserviceaccount.com"
  kms_key_id            = "projects/<kms>/locations/us-central1/keyRings/<anillo>/cryptoKeys/storage"
  network_id            = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id         = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"

  labels = { app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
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
| <a name="provider_google-beta"></a> [google-beta](#provider\_google-beta) | 8.12.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google-beta_google_cloud_run_v2_service.this](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_cloud_run_v2_service) | resource |
| [google_compute_region_network_endpoint_group.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_network_endpoint_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_container_port"></a> [container\_port](#input\_container\_port) | Puerto en el que escucha el contenedor. | `number` | `8080` | no |
| <a name="input_cpu"></a> [cpu](#input\_cpu) | Límite de CPU del contenedor. | `string` | `"1"` | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Protege el servicio contra borrado. false solo en ejemplos y pruebas. | `bool` | `true` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | `"app"` | no |
| <a name="input_env_vars"></a> [env\_vars](#input\_env\_vars) | Variables de entorno en claro (nombre => valor). Los secretos van en secret\_env. | `map(string)` | `{}` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_image"></a> [image](#input\_image) | Imagen del contenedor (Artifact Registry, por digest o etiqueta). | `string` | n/a | yes |
| <a name="input_ingress"></a> [ingress](#input\_ingress) | Ingreso permitido: INGRESS\_TRAFFIC\_INTERNAL\_LOAD\_BALANCER o INGRESS\_TRAFFIC\_INTERNAL\_ONLY. | `string` | `"INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"` | no |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | ID de la llave KMS (CMEK) que cifra la imagen del servicio. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_max_instances"></a> [max\_instances](#input\_max\_instances) | Instancias máximas. | `number` | `1` | no |
| <a name="input_memory"></a> [memory](#input\_memory) | Límite de memoria del contenedor. | `string` | `"512Mi"` | no |
| <a name="input_min_instances"></a> [min\_instances](#input\_min\_instances) | Instancias mínimas (0 permite escalar a cero). | `number` | `0` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC para Direct VPC egress: projects/<proyecto>/global/networks/<red>. | `string` | n/a | yes |
| <a name="input_network_tags"></a> [network\_tags](#input\_network\_tags) | Etiquetas de red de las instancias de Cloud Run, para reglas de firewall. | `list(string)` | `[]` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea el servicio (el de servicio en Shared VPC). | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del servicio. Solo us-central1 (primaria) o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_secret_env"></a> [secret\_env](#input\_secret\_env) | Variables de entorno tomadas de Secret Manager (nombre => {secret, version}). | <pre>map(object({<br/>    secret  = string<br/>    version = optional(string, "latest")<br/>  }))</pre> | `{}` | no |
| <a name="input_service_account_email"></a> [service\_account\_email](#input\_service\_account\_email) | Correo de la cuenta de servicio del servicio (no se usa la de Compute por defecto). | `string` | n/a | yes |
| <a name="input_subnetwork_id"></a> [subnetwork\_id](#input\_subnetwork\_id) | ID completo de la subred: projects/<proyecto>/regions/<región>/subnetworks/<subred>. | `string` | n/a | yes |
| <a name="input_vpc_egress"></a> [vpc\_egress](#input\_vpc\_egress) | Tráfico de salida por la VPC: ALL\_TRAFFIC o PRIVATE\_RANGES\_ONLY. | `string` | `"ALL_TRAFFIC"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_neg_id"></a> [neg\_id](#output\_neg\_id) | ID del NEG serverless, para el backend del balanceador. |
| <a name="output_service_id"></a> [service\_id](#output\_service\_id) | ID del servicio de Cloud Run. |
| <a name="output_service_name"></a> [service\_name](#output\_service\_name) | Nombre del servicio de Cloud Run. |
| <a name="output_service_uri"></a> [service\_uri](#output\_service\_uri) | URI del servicio (solo alcanzable según var.ingress). |
<!-- END_TF_DOCS -->

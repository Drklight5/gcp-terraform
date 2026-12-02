# compute-mig

Grupo de instancias administrado regional con plantilla Shielded VM, sin IP pública, disco con CMEK, autohealing y autoescalador.

- Sin `access_config` ni `ipv6_access_config`: las instancias no tienen IP pública.
- Shielded VM completo (secure boot, vTPM e integrity monitoring), OS Login y llaves SSH de proyecto bloqueadas.
- Subred por **ID completo**; `subnetwork_project` se deduce del ID, así que sirve con Shared VPC sin pasar nada más.
- Disco con CMEK (`disk_kms_key_id`) y cuenta de servicio propia (`service_account_email`).
- Por defecto `e2-small`, 1 instancia (`min_replicas = max_replicas = 1`).
- Health check regional propio para el autohealing.
- `instance_group` es el backend para el balanceador de la etapa 5.
- La plantilla no tiene `deletion_protection`; el módulo no expone esa variable.

> El autohealing necesita que la red permita los rangos de health check de Google (`35.191.0.0/16` y `130.211.0.0/22`) hacia las etiquetas de `network_tags` y el puerto de `health_check.port`. Esa regla de firewall la define la raíz, no este módulo.

## Uso

```hcl
module "mig" {
  source = "../../modules/compute-mig"

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  subnetwork_id         = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-app"
  disk_kms_key_id       = "projects/<kms>/locations/us-central1/keyRings/<anillo>/cryptoKeys/pd"
  service_account_email = "mig@banorte-common-lab-app.iam.gserviceaccount.com"
  network_tags          = ["app-mig"]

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

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google_compute_instance_template.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_instance_template) | resource |
| [google_compute_region_autoscaler.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_autoscaler) | resource |
| [google_compute_region_health_check.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_health_check) | resource |
| [google_compute_region_instance_group_manager.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/compute_region_instance_group_manager) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_auto_healing_initial_delay_sec"></a> [auto\_healing\_initial\_delay\_sec](#input\_auto\_healing\_initial\_delay\_sec) | Segundos que se espera tras crear una instancia antes de evaluar su salud. | `number` | `120` | no |
| <a name="input_cooldown_period_sec"></a> [cooldown\_period\_sec](#input\_cooldown\_period\_sec) | Segundos de espera del autoescalador tras iniciar una instancia. | `number` | `60` | no |
| <a name="input_cpu_target"></a> [cpu\_target](#input\_cpu\_target) | Utilización de CPU objetivo del autoescalador (0-1). | `number` | `0.6` | no |
| <a name="input_disk_kms_key_id"></a> [disk\_kms\_key\_id](#input\_disk\_kms\_key\_id) | ID de la llave KMS (CMEK) que cifra el disco de las instancias. | `string` | n/a | yes |
| <a name="input_disk_size_gb"></a> [disk\_size\_gb](#input\_disk\_size\_gb) | Tamaño del disco de arranque, en GB. | `number` | `20` | no |
| <a name="input_distribution_zones"></a> [distribution\_zones](#input\_distribution\_zones) | Zonas del grupo regional. Vacío deja que GCP elija; para una sola instancia use una zona. | `list(string)` | `[]` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | `"app"` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_health_check"></a> [health\_check](#input\_health\_check) | Health check HTTP del autohealing. | <pre>object({<br/>    port               = optional(number, 80)<br/>    request_path       = optional(string, "/")<br/>    check_interval_sec = optional(number, 10)<br/>    timeout_sec        = optional(number, 5)<br/>  })</pre> | `{}` | no |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_machine_type"></a> [machine\_type](#input\_machine\_type) | Tipo de máquina. | `string` | `"e2-small"` | no |
| <a name="input_max_replicas"></a> [max\_replicas](#input\_max\_replicas) | Máximo de instancias del autoescalador. | `number` | `1` | no |
| <a name="input_min_replicas"></a> [min\_replicas](#input\_min\_replicas) | Mínimo de instancias del autoescalador. | `number` | `1` | no |
| <a name="input_named_ports"></a> [named\_ports](#input\_named\_ports) | Puertos con nombre del grupo, para el balanceador (nombre => puerto). | `map(number)` | <pre>{<br/>  "http": 80<br/>}</pre> | no |
| <a name="input_network_tags"></a> [network\_tags](#input\_network\_tags) | Etiquetas de red de las instancias, para dirigir reglas de firewall (incluido el health check). | `list(string)` | `[]` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crean las instancias (el de servicio en Shared VPC). | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del grupo de instancias. Solo us-central1 (primaria) o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_service_account_email"></a> [service\_account\_email](#input\_service\_account\_email) | Correo de la cuenta de servicio de las instancias (no se usa la de Compute por defecto). | `string` | n/a | yes |
| <a name="input_source_image"></a> [source\_image](#input\_source\_image) | Imagen del disco de arranque (debe soportar Shielded VM). | `string` | `"projects/debian-cloud/global/images/family/debian-12"` | no |
| <a name="input_startup_script"></a> [startup\_script](#input\_startup\_script) | Script de arranque opcional. | `string` | `null` | no |
| <a name="input_subnetwork_id"></a> [subnetwork\_id](#input\_subnetwork\_id) | ID completo de la subred: projects/<proyecto>/regions/<región>/subnetworks/<subred>. | `string` | n/a | yes |
| <a name="input_subnetwork_project"></a> [subnetwork\_project](#input\_subnetwork\_project) | Proyecto dueño de la subred (host de Shared VPC). null lo deduce de subnetwork\_id. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_autoscaler_id"></a> [autoscaler\_id](#output\_autoscaler\_id) | ID del autoescalador regional. |
| <a name="output_health_check_id"></a> [health\_check\_id](#output\_health\_check\_id) | ID del health check del autohealing. |
| <a name="output_instance_group"></a> [instance\_group](#output\_instance\_group) | URL del grupo de instancias administrado (backend del balanceador). |
| <a name="output_instance_group_manager_id"></a> [instance\_group\_manager\_id](#output\_instance\_group\_manager\_id) | ID del grupo de instancias administrado. |
| <a name="output_instance_template_id"></a> [instance\_template\_id](#output\_instance\_template\_id) | ID de la plantilla de instancia. |
<!-- END_TF_DOCS -->

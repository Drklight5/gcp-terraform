# memorystore

Instancia de Memorystore para Redis en la red privada, con AUTH, TLS y CMEK.

- Nombre: `banorte-<entorno>-<dominio>-<name_suffix>`.
- **Red:** `connect_mode = "PRIVATE_SERVICE_ACCESS"` sobre `network_id` (la conexión y el rango los crea `network-spoke`); `reserved_ip_range` fija el rango.
- **Seguridad:** `auth_enabled = true` y `transit_encryption_mode = "SERVER_AUTHENTICATION"` (TLS en el puerto 6378). El cliente valida el servidor con la CA de `server_ca_certs`.
- **Valores por defecto:** tier `BASIC`, 1 GB y zona elegida por GCP.
- **AUTH:** la salida `auth_string` es sensible y **queda en el estado**: el recurso no tiene variante de solo escritura. El bucket de estado debe tener acceso restringido.

## Requisitos para aplicar

- Conexión de acceso a servicios privados en la VPC (`network-spoke`).
- El agente de servicio de Memorystore (`service-<número>@cloud-redis.iam.gserviceaccount.com`) con `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre `kms_key_id`; se otorga con el módulo `kms`.
- `deletion_protection` es `true` por defecto: hay que ponerlo en `false` y aplicar antes de destruir.

## Uso

```hcl
module "memorystore" {
  source = "../../modules/memorystore"

  project_id          = "banorte-dev-data-prj"
  environment         = "dev"
  domain              = "data"
  network_id          = module.network_spoke.network_id
  kms_key_id          = module.kms.crypto_key_id
  deletion_protection = false
  labels              = { app = "landing-zone", owner = "equipo-plataforma", cost_center = "0000" }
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
| [google_redis_instance.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/redis_instance) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Impide que Terraform borre la instancia. | `bool` | `true` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | Llave CMEK (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la misma región que la instancia. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_memory_size_gb"></a> [memory\_size\_gb](#input\_memory\_size\_gb) | Memoria en GB (1-300). | `number` | `1` | no |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo del nombre de la instancia (banorte-<entorno>-<dominio>-<name\_suffix>). | `string` | `"redis"` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC autorizada, con acceso a servicios privados (projects/<p>/global/networks/<n>). | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea la instancia. | `string` | n/a | yes |
| <a name="input_redis_version"></a> [redis\_version](#input\_redis\_version) | Versión de Redis (REDIS\_<mayor>\_<menor>). | `string` | `"REDIS_7_2"` | no |
| <a name="input_region"></a> [region](#input\_region) | Región de la instancia: us-central1 o us-east4. | `string` | `"us-central1"` | no |
| <a name="input_reserved_ip_range"></a> [reserved\_ip\_range](#input\_reserved\_ip\_range) | Nombre del rango de acceso a servicios privados donde se asigna la IP. null usa cualquiera de los rangos de la conexión. | `string` | `null` | no |
| <a name="input_tier"></a> [tier](#input\_tier) | BASIC (un nodo, sin réplica) o STANDARD\_HA (réplica en otra zona). | `string` | `"BASIC"` | no |
| <a name="input_zone"></a> [zone](#input\_zone) | Zona de la instancia dentro de region. null deja que GCP la elija. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_auth_string"></a> [auth\_string](#output\_auth\_string) | Cadena de AUTH. Sensible: queda en el estado de Terraform (el recurso no tiene variante de solo escritura). |
| <a name="output_host"></a> [host](#output\_host) | IP privada del endpoint principal. |
| <a name="output_id"></a> [id](#output\_id) | ID de la instancia. |
| <a name="output_name"></a> [name](#output\_name) | Nombre de la instancia. |
| <a name="output_port"></a> [port](#output\_port) | Puerto del endpoint principal. |
| <a name="output_server_ca_certs"></a> [server\_ca\_certs](#output\_server\_ca\_certs) | Certificados de la CA del servidor, para validar TLS en el cliente. |
<!-- END_TF_DOCS -->

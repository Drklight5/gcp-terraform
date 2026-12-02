# filestore

Instancia de Filestore NFS (opcional, costosa) en la red privada, con CMEK.

- **Apagado por defecto:** `enable_filestore = false`. Filestore cobra por la capacidad aprovisionada, con un mínimo de 1 TiB en `BASIC_HDD`, aunque no se use.
- Nombre: `banorte-<entorno>-<dominio>-<name_suffix>`.
- **Red:** `connect_mode = "PRIVATE_SERVICE_ACCESS"` sobre `network_id`; `reserved_ip_range` fija el rango. Sin IP pública.
- **Valores por defecto:** `BASIC_HDD`, 1024 GB, zona `us-central1-a`.
- Se monta como `<ip_addresses[0]>:/<file_share_name>`.

## Requisitos para aplicar

- Conexión de acceso a servicios privados en la VPC (`network-spoke`).
- El agente de servicio de Filestore (`service-<número>@cloud-filer.iam.gserviceaccount.com`) con `roles/cloudkms.cryptoKeyEncrypterDecrypter` sobre `kms_key_id`; se otorga con el módulo `kms`. La llave debe estar en la región de la zona.
- Comprobar en el primer `plan` contra GCP que el tier elegido admite CMEK; si `BASIC_HDD` lo rechaza, usar `ZONAL`.

## Uso

```hcl
module "filestore" {
  source = "../../modules/filestore"

  enable_filestore    = true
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
| [google_filestore_instance.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/filestore_instance) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_capacity_gb"></a> [capacity\_gb](#input\_capacity\_gb) | Capacidad del recurso compartido en GB. Mínimo 1024 (2560 en BASIC\_SSD). | `number` | `1024` | no |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Protege la instancia contra borrado en la API. | `bool` | `true` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | n/a | yes |
| <a name="input_enable_filestore"></a> [enable\_filestore](#input\_enable\_filestore) | Crea la instancia. false por defecto: Filestore cobra por la capacidad mínima del tier aunque no se use. | `bool` | `false` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_kms_key_id"></a> [kms\_key\_id](#input\_kms\_key\_id) | Llave CMEK (projects/<p>/locations/<region>/keyRings/<kr>/cryptoKeys/<k>), en la región de la zona. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Sufijo del nombre de la instancia (banorte-<entorno>-<dominio>-<name\_suffix>). | `string` | `"nfs"` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC con acceso a servicios privados (projects/<p>/global/networks/<n>). | `string` | n/a | yes |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea la instancia. | `string` | n/a | yes |
| <a name="input_reserved_ip_range"></a> [reserved\_ip\_range](#input\_reserved\_ip\_range) | Nombre del rango de acceso a servicios privados donde se asigna la IP. null usa cualquiera de los rangos de la conexión. | `string` | `null` | no |
| <a name="input_share_name"></a> [share\_name](#input\_share\_name) | Nombre del recurso compartido NFS. | `string` | `"share1"` | no |
| <a name="input_tier"></a> [tier](#input\_tier) | Tier de servicio: BASIC\_HDD (mínimo 1024 GB), BASIC\_SSD (mínimo 2560 GB) o ZONAL (mínimo 1024 GB). | `string` | `"BASIC_HDD"` | no |
| <a name="input_zone"></a> [zone](#input\_zone) | Zona de la instancia (los tiers BASIC y ZONAL son zonales), en us-central1 o us-east4. | `string` | `"us-central1-a"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_file_share_name"></a> [file\_share\_name](#output\_file\_share\_name) | Nombre del recurso compartido NFS (se monta como <ip>:/<file\_share\_name>); null con enable\_filestore = false. |
| <a name="output_ip_addresses"></a> [ip\_addresses](#output\_ip\_addresses) | IPs privadas de la instancia; lista vacía con enable\_filestore = false. |
| <a name="output_name"></a> [name](#output\_name) | Nombre de la instancia; null con enable\_filestore = false. |
<!-- END_TF_DOCS -->

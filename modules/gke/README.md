# gke

Clúster GKE privado con un node pool autoescalado (opcional, costoso: actívalo con `enable_gke` en la raíz que lo use).

- Nodos sin IP pública; endpoint privado por defecto (`enable_private_endpoint = true`) y `master_ipv4_cidr_block` /28 validado.
- Zonal por defecto (`regional = false`, 1 nodo `e2-medium`); regional con `regional = true`.
- Red y subred como **IDs completos** (`projects/<proyecto>/...`): sirve con un solo proyecto o con Shared VPC.
- Workload Identity, Binary Authorization (`PROJECT_SINGLETON_POLICY_ENFORCE`), Shielded Nodes, Dataplane V2 y canal `REGULAR`.
- CMEK: secrets de etcd (`database_encryption_kms_key_id`) y disco de los nodos (`boot_disk_kms_key_id`).
- Cuenta de servicio de los nodos por variable (`service_account_email`); no usa la de Compute por defecto.
- Backup for GKE opcional (`enable_backup_plan = false`; requiere `backup_kms_key_id`).
- `deletion_protection` por variable (`true` por defecto).
- Aviso conocido: el proveedor marca `remove_default_node_pool` como obsoleto; se mantiene por compatibilidad con versiones de GKE anteriores a 1.36.4.
- En Shared VPC, GKE intenta crear reglas de firewall en el proyecto host: la raíz debe darle permiso al agente de GKE o crearlas antes.

## Uso

```hcl
module "gke" {
  source = "../../modules/gke"

  project_id  = "banorte-common-lab-app"
  environment = "dev"

  network_id    = "projects/banorte-common-lab/global/networks/banorte-dev-net-vpc"
  subnetwork_id = "projects/banorte-common-lab/regions/us-central1/subnetworks/banorte-dev-net-subnet-gke"

  database_encryption_kms_key_id = "projects/<kms>/locations/us-central1/keyRings/<anillo>/cryptoKeys/gke"
  boot_disk_kms_key_id           = "projects/<kms>/locations/us-central1/keyRings/<anillo>/cryptoKeys/pd"
  service_account_email          = "nodos@banorte-common-lab-app.iam.gserviceaccount.com"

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
| <a name="provider_google-beta"></a> [google-beta](#provider\_google-beta) | 8.12.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [google-beta_google_container_cluster.this](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_container_cluster) | resource |
| [google-beta_google_container_node_pool.this](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_container_node_pool) | resource |
| [google-beta_google_gke_backup_backup_plan.this](https://registry.terraform.io/providers/hashicorp/google-beta/latest/docs/resources/google_gke_backup_backup_plan) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_backup_cron_schedule"></a> [backup\_cron\_schedule](#input\_backup\_cron\_schedule) | Cron (UTC) del respaldo. | `string` | `"0 3 * * *"` | no |
| <a name="input_backup_kms_key_id"></a> [backup\_kms\_key\_id](#input\_backup\_kms\_key\_id) | ID de la llave KMS que cifra los respaldos. Obligatoria si enable\_backup\_plan es true. | `string` | `null` | no |
| <a name="input_backup_retain_days"></a> [backup\_retain\_days](#input\_backup\_retain\_days) | Días de retención de cada respaldo. | `number` | `7` | no |
| <a name="input_binary_authorization_mode"></a> [binary\_authorization\_mode](#input\_binary\_authorization\_mode) | Modo de Binary Authorization: PROJECT\_SINGLETON\_POLICY\_ENFORCE o DISABLED. | `string` | `"PROJECT_SINGLETON_POLICY_ENFORCE"` | no |
| <a name="input_boot_disk_kms_key_id"></a> [boot\_disk\_kms\_key\_id](#input\_boot\_disk\_kms\_key\_id) | ID de la llave KMS (CMEK) del disco de arranque de los nodos. | `string` | n/a | yes |
| <a name="input_database_encryption_kms_key_id"></a> [database\_encryption\_kms\_key\_id](#input\_database\_encryption\_kms\_key\_id) | ID de la llave KMS (projects/.../cryptoKeys/<llave>) que cifra los secrets de etcd. | `string` | n/a | yes |
| <a name="input_deletion_protection"></a> [deletion\_protection](#input\_deletion\_protection) | Protege el clúster contra borrado. false solo en ejemplos y pruebas. | `bool` | `true` | no |
| <a name="input_disk_size_gb"></a> [disk\_size\_gb](#input\_disk\_size\_gb) | Tamaño del disco de arranque de cada nodo, en GB. | `number` | `30` | no |
| <a name="input_domain"></a> [domain](#input\_domain) | Dominio funcional usado en los nombres (banorte-<entorno>-<dominio>-<recurso>). | `string` | `"app"` | no |
| <a name="input_enable_backup_plan"></a> [enable\_backup\_plan](#input\_enable\_backup\_plan) | Crea un plan de Backup for GKE (cobra por almacenamiento). | `bool` | `false` | no |
| <a name="input_enable_private_endpoint"></a> [enable\_private\_endpoint](#input\_enable\_private\_endpoint) | true deja el endpoint del plano de control solo con IP privada. | `bool` | `true` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Entorno: dev, qa o prod. | `string` | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. El módulo agrega env y managed\_by = terraform. | `map(string)` | n/a | yes |
| <a name="input_machine_type"></a> [machine\_type](#input\_machine\_type) | Tipo de máquina de los nodos. | `string` | `"e2-medium"` | no |
| <a name="input_master_authorized_networks"></a> [master\_authorized\_networks](#input\_master\_authorized\_networks) | Redes autorizadas a llegar al plano de control (cidr\_block y display\_name). | <pre>list(object({<br/>    cidr_block   = string<br/>    display_name = string<br/>  }))</pre> | `[]` | no |
| <a name="input_master_ipv4_cidr_block"></a> [master\_ipv4\_cidr\_block](#input\_master\_ipv4\_cidr\_block) | CIDR /28 (RFC 1918) del plano de control. No debe solaparse con la VPC ni con on-premises. | `string` | `"172.16.0.0/28"` | no |
| <a name="input_max_node_count"></a> [max\_node\_count](#input\_max\_node\_count) | Máximo de nodos por zona del autoescalado. | `number` | `1` | no |
| <a name="input_min_node_count"></a> [min\_node\_count](#input\_min\_node\_count) | Mínimo de nodos por zona del autoescalado. | `number` | `1` | no |
| <a name="input_network_id"></a> [network\_id](#input\_network\_id) | ID completo de la VPC: projects/<proyecto>/global/networks/<red>. | `string` | n/a | yes |
| <a name="input_node_count"></a> [node\_count](#input\_node\_count) | Nodos iniciales por zona del node pool. | `number` | `1` | no |
| <a name="input_pods_range_name"></a> [pods\_range\_name](#input\_pods\_range\_name) | Nombre del rango secundario de la subred para pods. | `string` | `"gke-pods"` | no |
| <a name="input_project_id"></a> [project\_id](#input\_project\_id) | ID del proyecto donde se crea el clúster (el de servicio en Shared VPC). | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | Región del clúster. Solo us-central1 (primaria) o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_regional"></a> [regional](#input\_regional) | true crea un clúster regional (3 zonas); false, zonal en var.zone. | `bool` | `false` | no |
| <a name="input_service_account_email"></a> [service\_account\_email](#input\_service\_account\_email) | Correo de la cuenta de servicio de los nodos (no se usa la de Compute por defecto). | `string` | n/a | yes |
| <a name="input_services_range_name"></a> [services\_range\_name](#input\_services\_range\_name) | Nombre del rango secundario de la subred para servicios. | `string` | `"gke-services"` | no |
| <a name="input_subnetwork_id"></a> [subnetwork\_id](#input\_subnetwork\_id) | ID completo de la subred: projects/<proyecto>/regions/<región>/subnetworks/<subred>. | `string` | n/a | yes |
| <a name="input_zone"></a> [zone](#input\_zone) | Zona del clúster zonal. Debe pertenecer a var.region. | `string` | `"us-central1-a"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_backup_plan_id"></a> [backup\_plan\_id](#output\_backup\_plan\_id) | ID del plan de Backup for GKE, o null si enable\_backup\_plan = false. |
| <a name="output_ca_certificate"></a> [ca\_certificate](#output\_ca\_certificate) | Certificado de la CA del clúster (base64). |
| <a name="output_cluster_id"></a> [cluster\_id](#output\_cluster\_id) | ID del clúster. |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Nombre del clúster. |
| <a name="output_endpoint"></a> [endpoint](#output\_endpoint) | Endpoint del plano de control. |
| <a name="output_location"></a> [location](#output\_location) | Región o zona del clúster. |
| <a name="output_node_pool_name"></a> [node\_pool\_name](#output\_node\_pool\_name) | Nombre del node pool. |
| <a name="output_workload_pool"></a> [workload\_pool](#output\_workload\_pool) | Pool de Workload Identity del clúster. |
<!-- END_TF_DOCS -->

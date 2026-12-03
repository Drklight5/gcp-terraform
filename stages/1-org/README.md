# 1-org

Estructura de la organización, políticas, proyectos comunes, auditoría e IAM de grupos. Se ejecuta como `sa-tf-org` (creada en `0-bootstrap`) y lee `0-bootstrap` con `terraform_remote_state`.

## Qué crea

- **Carpetas** `common`, `dev`, `qa` y `prod` (con protección contra borrado).
- **Proyectos** con `project-factory`, sin red `default` y con `deletion_policy = PREVENT`. La disposición se elige con `project_layout`:

  - `single` (**por defecto**, pensado para el laboratorio): un solo proyecto, `banorte-common-lab`, en la carpeta `common`, con las APIs de todos. La cuenta de facturación limita los proyectos vinculados (5), así que se usa uno. Sin aislamiento entre entornos: en la etapa 3 el hub y los spokes son redes VPC dentro del mismo proyecto, que además es el **host de Shared VPC**; los servicios van en `banorte-common-lab-app`, que crea 4-projects. Los desarrolladores (`grp-devs`) reciben sus roles también en ese proyecto.
  - `full`: siete proyectos.

    | Clave | ID | Carpeta |
    |---|---|---|
    | `common_net_hub` | `banorte-common-net-hub` | common |
    | `common_logging` | `banorte-common-logging` | common |
    | `common_security` | `banorte-common-security` | common |
    | `common_backup` | `banorte-common-backup` | common |
    | `dev_net_spoke` | `banorte-dev-net-spoke` | dev |
    | `qa_net_spoke` | `banorte-qa-net-spoke` | qa |
    | `prod_net_spoke` | `banorte-prod-net-spoke` | prod |

  Las salidas `project_ids` y `project_numbers` conservan siempre las siete claves; con `single` todas apuntan al proyecto único, así que las etapas siguientes no cambian de interfaz. Cambiar de disposición después **recrea** proyectos. Los IDs de proyecto son únicos en todo Google Cloud: si alguno ya está tomado, define `project_id_suffix` (máx. 6 caracteres).
- **Políticas de organización** (`google_org_policy_policy`), ver abajo.
- **Auditoría:** módulo `log-export` (sink de organización con `include_children` y bucket de logs en el proyecto de logging, que con `single` es `banorte-common-lab`) y módulo `firewall` (llave de etiquetas seguras `banorte-common-net-fw` con `web`, `app`, `db` y `admin`).
- **IAM de los seis grupos**, ver abajo.

## Políticas de organización

| Restricción | Versión | Nota |
|---|---|---|
| `compute.vmExternalIpAccess` | managed (`compute.managed.vmExternalIpAccess`) | Admite excepciones por etiqueta y dry-run. |
| `iam.disableServiceAccountKeyCreation` | legacy (ya activa, se importa) y managed | La organización ya la traía activa; no se puede apagar. |
| `gcp.resourceLocations` | legacy | Solo `us-central1` y `us-east4`. No existe versión managed. |
| `storage.publicAccessPrevention` | legacy | No existe versión managed. **Corta el acceso público a buckets existentes en toda la organización.** |
| `storage.uniformBucketLevelAccess` | legacy (ya activa, se importa) | No se puede apagar. |
| `compute.requireShieldedVm` | legacy | No existe versión managed. |
| `iam.allowedPolicyMemberDomains` | managed (`iam.managed.allowedPolicyMembers`) | Detrás de `enable_domain_restriction = false`. |

- Afectan a **todos** los proyectos de la organización, también a los que no son de esta landing zone. En un laboratorio, `org_policies` permite omitir cada política nueva (por ejemplo `{ public_access_prevention = false }`).
- Las políticas se crean después de los proyectos.
- `enable_domain_restriction`: la organización es independiente (sin Cloud Identity ni ID de cliente), así que la versión legacy no sirve: solo acepta un ID de cliente de Workspace o toda la organización. La managed permite la organización completa más miembros individuales (`iam_groups` y `domain_restriction_members`). Si se activa sin incluir a quien ejecuta Terraform, esa persona queda bloqueada. No se ha probado con grupos `@googlegroups.com`.

## Bucket de logs de auditoría

`log_bucket_locked` está en `false`. Bloquearlo es **irreversible**: no se puede cambiar la retención ni borrar el bucket hasta que venzan todos los logs (y entonces solo con soporte de Google). Confírmalo antes de ponerlo en `true`. `log_retention_days` vale 30 por defecto; más de 30 días tiene costo.

## Grupos

`iam_groups` es obligatoria y sensible (el plan no muestra los correos). Cada una de las seis claves recibe `email` (Grupo de Google, por ejemplo `@googlegroups.com`) o, si IAM no acepta el grupo, `users`: lista de correos que reciben los roles directamente.

| Grupo | Alcance | Roles |
|---|---|---|
| `grp-org-admins` | organización | `resourcemanager.organizationAdmin`, `folderAdmin`, `projectCreator`, `orgpolicy.policyAdmin` |
| `grp-network-admins` | organización | `compute.networkAdmin`, `compute.securityAdmin`, `compute.xpnAdmin`, `dns.admin` |
| `grp-security-admins` | organización | `iam.securityReviewer`, `orgpolicy.policyViewer`, `cloudkms.admin`, `secretmanager.admin`, `accesscontextmanager.policyAdmin`, `securitycenter.admin`, `logging.viewer` |
| `grp-devs` | carpeta `dev` | `container.developer`, `run.developer`, `compute.viewer`, `logging.viewer`, `monitoring.viewer` |
| `grp-auditores` | organización y proyecto de logs | `iam.securityReviewer`, `organizationViewer`, `folderViewer`, `orgpolicy.policyViewer`, `cloudasset.viewer`, `logging.viewer`; y `logging.viewAccessor` solo sobre la vista `_AllLogs` del bucket de auditoría |
| `grp-billing-admins` | organización | `billing.viewer`. `billing.admin` sobre la cuenta se otorga en `0-bootstrap` (`billing_admin_members`) |

Las claves de los recursos no contienen correos, pero el ID de cada binding sí aparece en los mensajes de refresco de Terraform: los logs del CI deben pasar por `.github/scripts/mask.py`.

## Shared VPC

| Proyecto | Papel | Lo crea |
|---|---|---|
| `terraform-bnt` | Semilla: estado, WIF y cuentas del pipeline | 0-bootstrap |
| `banorte-common-lab` | **Host de Shared VPC** (con `single`; con `full`, los tres `banorte-<env>-net-spoke`) | 1-org |
| `banorte-common-lab-app` | Proyecto de servicio: GKE, VM, Cloud Run, Cloud SQL… | 4-projects |

- `enable_shared_vpc_host` (por defecto `true`) crea `google_compute_shared_vpc_host_project` aquí y no en 3-networks: la etapa 3 se apaga y GCP no deja deshabilitar un host con proyectos de servicio adjuntos.
- Los proyectos host tienen `container.googleapis.com` activa (GKE en Shared VPC lo exige también en el host).
- `sa-tf-projects` recibe `roles/resourcemanager.projectIamAdmin` **sobre el host, con condición**: solo puede otorgar `roles/compute.networkUser`, `roles/container.hostServiceAgentUser` y `roles/cloudkms.cryptoKeyEncrypterDecrypter`. 4-projects los da a los agentes del proyecto de servicio. El permiso de KMS a nivel proyecto cubre todas las llaves del host; para el laboratorio es aceptable.
- Salida `shared_vpc_host_project_ids` (`dev`, `qa`, `prod`): proyecto host de cada entorno. La carpeta del proyecto de servicio es `folder_ids["common"]`.
- Al aplicar en el pipeline, el plan solo debe **agregar** el host, la API y el permiso; si propone reemplazar `banorte-common-lab` o una carpeta, no se aprueba.

## Permisos de sa-tf-security (para 2-security)

KMS, Secret Manager y Access Context Manager los tiene a nivel organización desde `0-bootstrap`. Aquí se le agregan, sobre los proyectos comunes:

| Rol | Proyecto | Para qué |
|---|---|---|
| `roles/backupdr.admin` | proyecto de respaldos | Crear la bóveda de Backup and DR. |
| `roles/serviceusage.serviceUsageConsumer` | proyecto de seguridad | Crear el agente de servicio de Secret Manager, necesario para el CMEK de los secretos. |

## Permiso de sa-tf-workloads sobre la bóveda de respaldos

| Rol | Proyecto | Para qué |
|---|---|---|
| `roles/backupdr.userv2` | proyecto de respaldos | `backupdr.backupPlans.create`, `backupPlans.use` y `backupVaults.associate`: crear el plan de respaldo de VM de `5-workloads/prod` (debe estar en el proyecto de la bóveda) y asociarlo. Es el rol más acotado que reúne los tres permisos; cubre toda la bóveda del proyecto. |

## Observabilidad de la organización

`observability.tf` usa `modules/observability` en el proyecto del hub (donde 3-networks crea los túneles):

- Alerta `vpn-down` (túnel de VPN caído) y un dashboard con el estado de la VPN. Los correos salen de `alert_emails`; sin ellos las alertas se crean sin canal. Slack se agrega a mano en la consola, para no guardar su token en el estado.
- `enable_asset_feed` (apagado por defecto): feed de Cloud Asset Inventory de la organización hacia un tema de Pub/Sub en el proyecto de logging. Requiere `roles/cloudasset.owner` para `sa-tf-org` (0-bootstrap, a mano).
- `enable_scc_notification` (apagado por defecto): hallazgos HIGH y CRITICAL de Security Command Center hacia otro tema. Requiere SCC activado en la organización y `roles/securitycenter.notificationConfigEditor` para `sa-tf-org` (0-bootstrap, a mano). Si SCC no puede publicar en el tema, no llegan hallazgos: se confirma en el primer apply.

El proyecto de logging habilita además `pubsub.googleapis.com` y `cloudasset.googleapis.com`. Las alertas de cada entorno viven en `5-workloads`.

## Ejecución

Requiere `0-bootstrap` aplicado (roles de `sa-tf-org`, APIs del proyecto semilla y estado en el bucket).

```bash
cp terraform.tfvars.example terraform.tfvars   # completar; está en .gitignore
terraform init -backend-config="bucket=<bucket-de-estado>" -backend-config="prefix=1-org"
terraform plan
```

- Se aplica desde el CI como `sa-tf-org`: así la cuenta queda como `owner` de los proyectos que crea y puede planearlos después. Con tu usuario faltarían `logging.configWriter` y `tagAdmin`.
- Cada proyecto nuevo se vincula a la cuenta de facturación, que tiene un límite de 5 proyectos vinculados (incluido el semilla y cualquier proyecto de prueba): por eso la disposición por defecto es `single`. Para `full`, libera cupo o pide un aumento de cuota.
- Las dos políticas ya activas se importan (`import`): si la organización no las tiene, quita los bloques `import` de `policies.tf`.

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
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_firewall_tags"></a> [firewall\_tags](#module\_firewall\_tags) | ../../modules/firewall | n/a |
| <a name="module_log_export"></a> [log\_export](#module\_log\_export) | ../../modules/log-export | n/a |
| <a name="module_projects"></a> [projects](#module\_projects) | ../../modules/project-factory | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [google_folder.this](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/folder) | resource |
| [google_folder_iam_member.devs](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/folder_iam_member) | resource |
| [google_org_policy_policy.allowed_policy_members](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |
| [google_org_policy_policy.enforced](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |
| [google_org_policy_policy.resource_locations](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/org_policy_policy) | resource |
| [google_organization_iam_member.groups](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/organization_iam_member) | resource |
| [google_project_iam_member.auditors_log_view](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.devs_lab_project](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.tf_security_backup](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [google_project_iam_member.tf_security_identity](https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/project_iam_member) | resource |
| [terraform_remote_state.bootstrap](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_billing_account"></a> [billing\_account](#input\_billing\_account) | Cuenta de facturación de los proyectos (XXXXXX-XXXXXX-XXXXXX). | `string` | n/a | yes |
| <a name="input_domain_restriction_members"></a> [domain\_restriction\_members](#input\_domain\_restriction\_members) | Miembros adicionales permitidos si enable\_domain\_restriction = true (user:<correo>, group:<correo>). Incluye a quien ejecuta Terraform. | `list(string)` | `[]` | no |
| <a name="input_enable_domain_restriction"></a> [enable\_domain\_restriction](#input\_enable\_domain\_restriction) | Restringe quién puede recibir roles IAM (iam.managed.allowedPolicyMembers). La organización es independiente (sin Cloud Identity ni ID de cliente): se permiten los miembros de la organización y los de iam\_groups y domain\_restriction\_members. Activarla puede bloquear a quien no esté listado. | `bool` | `false` | no |
| <a name="input_iam_groups"></a> [iam\_groups](#input\_iam\_groups) | Los seis grupos de la landing zone. Cada uno recibe `email` (Grupo de Google, p. ej. @googlegroups.com) o, si IAM no lo acepta, `users`: lista de correos que reciben los roles directamente (tiene prioridad sobre email). Claves: grp-org-admins, grp-network-admins, grp-security-admins, grp-devs, grp-auditores, grp-billing-admins. | <pre>map(object({<br/>    email = optional(string)<br/>    users = optional(list(string), [])<br/>  }))</pre> | n/a | yes |
| <a name="input_labels"></a> [labels](#input\_labels) | Etiquetas obligatorias: app, owner, cost\_center. env se fija por proyecto y managed\_by a terraform. | `map(string)` | <pre>{<br/>  "app": "landing-zone",<br/>  "cost_center": "0000",<br/>  "owner": "equipo-plataforma"<br/>}</pre> | no |
| <a name="input_log_bucket_locked"></a> [log\_bucket\_locked](#input\_log\_bucket\_locked) | Bloquea el bucket de logs de auditoría. IRREVERSIBLE: no se puede cambiar la retención ni borrar el bucket mientras tenga logs. | `bool` | `false` | no |
| <a name="input_log_retention_days"></a> [log\_retention\_days](#input\_log\_retention\_days) | Días de retención del bucket de logs de auditoría (1 a 3650). Más de 30 tiene costo. | `number` | `30` | no |
| <a name="input_org_id"></a> [org\_id](#input\_org\_id) | ID numérico de la organización. | `string` | n/a | yes |
| <a name="input_org_policies"></a> [org\_policies](#input\_org\_policies) | Políticas de organización a aplicar. false omite la política (en un laboratorio, para no afectar otros proyectos). iam.disableServiceAccountKeyCreation (legacy) y storage.uniformBucketLevelAccess ya estaban activas en la organización y se mantienen siempre. | <pre>object({<br/>    vm_external_ip_access    = optional(bool, true)<br/>    disable_sa_key_creation  = optional(bool, true)<br/>    resource_locations       = optional(bool, true)<br/>    public_access_prevention = optional(bool, true)<br/>    require_shielded_vm      = optional(bool, true)<br/>  })</pre> | `{}` | no |
| <a name="input_primary_region"></a> [primary\_region](#input\_primary\_region) | Región primaria: us-central1 o us-east4 (DR). | `string` | `"us-central1"` | no |
| <a name="input_project_id_suffix"></a> [project\_id\_suffix](#input\_project\_id\_suffix) | Sufijo opcional (hasta 6 caracteres) para los IDs de proyecto, p. ej. "a1b2" da banorte-common-logging-a1b2. Útil si un ID ya está tomado. | `string` | `""` | no |
| <a name="input_project_layout"></a> [project\_layout](#input\_project\_layout) | Disposición de proyectos: "single" crea solo banorte-common-lab (laboratorio; sin aislamiento entre entornos ni Shared VPC) y "full" crea los siete (common-net-hub, common-logging, common-security, common-backup y un net-spoke por entorno). Cambiarla después recrea proyectos. | `string` | `"single"` | no |
| <a name="input_state_bucket"></a> [state\_bucket](#input\_state\_bucket) | Bucket de estado de Terraform (salida tfstate\_bucket de 0-bootstrap). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_folder_ids"></a> [folder\_ids](#output\_folder\_ids) | IDs de las carpetas (folders/<id>) por nombre: common, dev, qa, prod. |
| <a name="output_log_bucket"></a> [log\_bucket](#output\_log\_bucket) | Bucket de logs de auditoría: projects/<p>/locations/<l>/buckets/<b>. |
| <a name="output_log_sink_name"></a> [log\_sink\_name](#output\_log\_sink\_name) | Nombre del sink de auditoría de la organización. |
| <a name="output_project_ids"></a> [project\_ids](#output\_project\_ids) | IDs de proyecto por clave (con project\_layout = single todas apuntan a banorte-common-lab): common\_net\_hub, common\_logging, common\_security, common\_backup, dev\_net\_spoke, qa\_net\_spoke, prod\_net\_spoke. |
| <a name="output_project_layout"></a> [project\_layout](#output\_project\_layout) | Disposición de proyectos aplicada: single o full. |
| <a name="output_project_numbers"></a> [project\_numbers](#output\_project\_numbers) | Números de proyecto por clave. |
| <a name="output_tag_key_id"></a> [tag\_key\_id](#output\_tag\_key\_id) | ID de la llave de etiqueta de firewall (tagKeys/<número>). |
| <a name="output_tag_key_namespaced_name"></a> [tag\_key\_namespaced\_name](#output\_tag\_key\_namespaced\_name) | Nombre con espacio de nombres de la llave de etiqueta de firewall. |
| <a name="output_tag_value_ids"></a> [tag\_value\_ids](#output\_tag\_value\_ids) | IDs de los valores de etiqueta (tagValues/<número>): web, app, db, admin. |
<!-- END_TF_DOCS -->

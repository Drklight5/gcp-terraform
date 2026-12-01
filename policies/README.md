# policies

Reglas Rego para [Conftest](https://www.conftest.dev/) que evalúan el plan de Terraform en JSON. `.github/workflows/pr-plan.yml` las aplica en cada PR.

## Reglas

Se evalúa todo recurso administrado que exista tras el apply (también los que no cambian). Los borrados y los data sources se omiten.

| Prefijo | Archivo | Rechaza |
|---|---|---|
| `[bucket-public-access]` | `buckets.rego` | Buckets sin `public_access_prevention = "enforced"`. |
| `[shielded-vm]` | `shielded_vm.rego` | VM y plantillas sin `shielded_instance_config` con arranque seguro, vTPM y monitoreo de integridad. |
| `[public-ip]` | `public_ip.rego` | VM y plantillas con `access_config` o `ipv6_access_config`, o cuya interfaz se conoce hasta el apply. |
| `[labels]` | `labels.rego` | Recursos sin `env`, `app`, `owner`, `cost_center` y `managed_by = "terraform"`. |
| `[region]` | `regions.rego` | Regiones, zonas o ubicaciones fuera de `us-central1` y `us-east4`, en recursos y en bloques `provider`; replicación automática de secretos. |

Criterios que conviene conocer:

- Ante un valor ausente o desconocido las reglas de bucket, Shielded VM, IP pública y etiquetas **rechazan**. Las VM creadas desde una plantilla o imagen deben declarar `shielded_instance_config` y `network_interface`.
- La regla de regiones permite `global` y las dual-regiones personalizadas formadas por `us-central1` y `us-east4`. Una ubicación desconocida solo genera una advertencia.
- Los provider de módulos hijos no se evalúan; sí los recursos que crean.

## Etiquetas: tipos exentos

La regla aplica a los tipos `google_*` salvo:

- los de la lista `exempt_types` de `labels.rego`;
- los recursos IAM (`*_iam_member`, `*_iam_binding`, `*_iam_policy`, `*_iam_audit_config`).

Un tipo que no esté en la lista se rechaza si no tiene las etiquetas. Si el tipo no acepta labels, agrégalo a `exempt_types`. Si las guarda en otro atributo (`user_labels`, `resource_labels`...), agrégalo a `label_paths`.

## Uso

```bash
# Pruebas de las políticas
conftest verify --policy policies

# Evaluar un plan
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
conftest test plan.json --policy policies
```

`examples/plan_violaciones.json` viola todas las reglas (`conftest test` termina con código 1) y `examples/plan_conforme.json` las cumple.

El plan en JSON contiene los valores de las variables: no lo versiones ni lo publiques.

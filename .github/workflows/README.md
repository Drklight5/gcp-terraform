# Workflows

| Workflow | Cuándo corre | Qué hace |
|---|---|---|
| `pr-validate.yml` | PR a `main` | `fmt`, `validate`, `test`, `tflint` y `checkov`, sin credenciales. |
| `pr-plan.yml` | PR a `main` | `plan`, [políticas OPA](../../policies/README.md), costo y comentario en el PR. |
| `apply.yml` | Merge a `main` o ejecución manual | Aplica las etapas 1 a 5. |
| `apply-root.yml` | Lo llama `apply.yml` | Plan y apply de una raíz. |

`stages/0-bootstrap` se aplica siempre a mano.

## apply

Cada job se autentica con Workload Identity Federation como la cuenta de su etapa, hace `init`, guarda el plan en un archivo y aplica **ese mismo archivo**.

### Qué se aplica

| Raíz | Al hacer merge a `main` | Al promover (manual) |
|---|---|---|
| `1-org`, `2-security`, `4-projects` | Entorno `org`, si cambió | No se promueven |
| `3-networks/hub` | Entorno `dev`, si cambió | Con `etapa = 3-networks`: entorno destino |
| `3-networks/onprem-sim` | Entorno `dev`, si cambió y `ENABLE_ONPREM_SIM = true` | No se aplica |
| `<etapa>/envs/<entorno>` (3 y 5) | Solo `envs/dev` modificados, entorno `dev` | `envs/qa` o `envs/prod` de la etapa elegida |

Una raíz cuenta como modificada si cambian sus archivos, los comunes de su etapa o un módulo que usa. Las raíces sin recursos se omiten.

### Backend en cada raíz

Terraform solo lee los `.tf` de la carpeta donde se ejecuta. Cada raíz declara su propio `backend.tf`: `1-org`, `2-security`, `4-projects`, cada `envs/<entorno>` de las etapas 3 y 5, `hub` y `onprem-sim`. El `backend.tf` de la carpeta de la etapa no lo heredan sus subcarpetas.

```hcl
terraform {
  backend "gcs" {}
}
```

El bucket y el prefijo los pasa el workflow en `init`. Si el bloque falta, `pr-plan` y `apply` fallan antes de `init`: sin él, el estado quedaría en el runner y se perdería.

### Orden

```
1-org → 2-security → 3-networks/hub → 3-networks/onprem-sim → 3-networks/envs/<entorno> → 4-projects → 5-workloads
```

Un job omitido no detiene la cadena. Un fallo, o una aprobación rechazada, detiene todo lo que sigue.

### Promover a qa o prod

En GitHub: **Actions → apply → Run workflow**, sobre `main`. O con la CLI:

```bash
gh workflow run apply.yml -f etapa=3-networks -f entorno=qa
```

Se promueve una etapa por ejecución, con el código actual de `main`. El workflow no obliga a pasar por qa antes de prod ni a respetar el orden entre ejecuciones: hazlo con 3 y 5 (la 4 no se promueve), primero en qa y después en prod.

## Aprobaciones

- Un entorno de GitHub **se conforma con la aprobación de uno de los revisores listados**, aunque haya varios.
- **Las dos aprobaciones de prod** salen de las **2 aprobaciones del PR** (ruleset de `main`) **más la del entorno `prod`**: dos personas aprueban el cambio antes del merge y, al promoverlo, un revisor del entorno `prod` autoriza la ejecución.
- `org` exige revisores: ningún cambio de `1-org`, `2-security` o `4-projects` se aplica sin esa aprobación.

Ten en cuenta:

- La aprobación ocurre **antes** de que el job genere su plan. Quien aprueba autoriza el commit; el plan que puede revisar es el comentario de `pr-plan` en el PR. Si la infraestructura cambió desde entonces, el plan aplicado puede diferir: revisa el log del job.
- GitHub pide la aprobación por job. Promover `3-networks` a prod la pide para el hub y de nuevo para `envs/prod`.
- El hub es común a todos los entornos y en un merge se aplica con `dev`: antes de ese apply solo lo protegen las aprobaciones del PR.

## Configuración requerida

En **Settings** del repositorio:

| Ajuste | Valor |
|---|---|
| Entorno `org` | Revisores obligatorios. Ramas de despliegue: solo `main`. |
| Entorno `dev` | Ramas de despliegue: solo `main`. |
| Entorno `qa` | Ramas de despliegue: solo `main`. |
| Entorno `prod` | Revisores obligatorios. Ramas de despliegue: solo `main`. |
| Ruleset de `main` | 2 aprobaciones por PR y check requerido `pr-plan`. |
| Variable `ENABLE_ONPREM_SIM` | `true` solo mientras se use la demo; sin ella, `onprem-sim` no se aplica. |

Las demás variables y secretos están en el [README raíz](../../README.md#validación-en-pull-requests).

Antes de aplicar con `org` o `prod`, el workflow comprueba que el entorno exista y tenga revisores obligatorios; si no, no aplica nada. GitHub crea sin protección cualquier entorno inexistente que un job mencione. El workflow **no** comprueba el ruleset ni las ramas de despliegue, y sin esa restricción una rama con el workflow modificado puede usar las mismas credenciales.

## Operación

- Los merges se aplican de uno en uno y en orden (hasta 100 en cola). Un job que espera aprobación detiene los merges siguientes; GitHub lo descarta a los 30 días.
- Dos ejecuciones nunca aplican a la vez la misma raíz.
- No vuelvas a ejecutar corridas antiguas: aplican código antiguo. **Re-run failed jobs** es seguro solo si ningún merge posterior tocó esas raíces.
- Un merge que quita todos los recursos de una raíz de dev (o compartida) los destruye. Una promoción omite las raíces sin recursos, y una carpeta eliminada no se aplica: en esos casos destruye a mano.
- `apply` no evalúa las políticas OPA: depende de que `pr-plan` sea un check requerido.
- La salida de Terraform queda en logs públicos. Solo se enmascaran la cuenta de facturación y el ID de la organización. El plan no se sube como artefacto.

La detección de deriva (drift) y los entornos efímeros aún no están implementados (fase 6).

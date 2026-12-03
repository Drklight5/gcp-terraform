# Respuesta a drift

Qué hacer cuando el workflow `drift` abre o actualiza el issue **«Drift detectado»**. El workflow (`.github/workflows/drift.yml`) corre `terraform plan -detailed-exitcode` de todas las raíces salvo `0-bootstrap`, que se revisa a mano.

> Mientras se use la prueba gratuita, `drift` solo corre por `workflow_dispatch` (el cron está comentado). Ver `.github/workflows/README.md`.

## Qué significa cada estado

| Estado | Significado | Acción |
|---|---|---|
| ✅ sin cambios | `plan` sin diferencias | Ninguna |
| 💤 apagada | Etapa 3 o 5 cuyo plan solo propone **crear** todo y el estado no tiene recursos | Ninguna: está apagada a propósito (por ejemplo `ephemeral-dev` en dev) |
| ⚠️ drift | El plan propone cambios | Seguir este runbook |
| ❌ error | El plan no pudo ejecutarse (permisos, backend, API) | Revisar el log del job; **no** es drift, pero la raíz queda sin verificar |

El issue lista cada raíz con su estado y las direcciones de los recursos con su acción; **no** incluye valores (el repositorio es público). Una ejecución posterior lo actualiza si sigue abierto.

## Procedimiento

### 1. Triage (≤ 1 día hábil)

1. Abre el issue y la ejecución enlazada. Anota qué raíces y qué recursos aparecen.
2. Compara con la actividad reciente: ¿hay un merge a `main` sin aplicar, un apply fallido o una promoción pendiente? Revisa las ejecuciones del workflow `apply`.
3. Revisa quién cambió el recurso en GCP: Cloud Audit Logs (Registro de actividad del administrador) del proyecto del recurso.

```bash
gcloud logging read 'protoPayload.methodName:("Update" OR "Patch" OR "Delete" OR "Set") AND protoPayload.resourceName:"<recurso>"' \
  --project=<proyecto> --freshness=7d --limit=20 --format="table(timestamp,protoPayload.authenticationInfo.principalEmail,protoPayload.methodName)"
```

<!-- TODO: confirmar que el sink de auditoría de la organización (log-export) conserva estos registros durante el periodo de interés. -->

### 2. Clasificar

| Causa | Cómo reconocerla | Decisión |
|---|---|---|
| **Cambio pendiente de aplicar** | Un merge a `main` no se aplicó (job en espera de aprobación, fallo), o una promoción a qa/prod está pendiente | Aplicar por el flujo normal (`apply` o promoción). Si es qa/prod, pendiente de promoción **no es** drift: es una promoción atrasada |
| **Cambio manual legítimo** (emergencia) | Alguien cambió el recurso en la consola o con `gcloud` | Llevar el cambio al código por PR y aplicar; el drift desaparece |
| **Cambio manual no autorizado o accidental** | Sin ticket ni PR | Revertir aplicando de nuevo la raíz (Terraform restaura lo definido en el código) |
| **Cambio del lado de Google** | El recurso cambia solo (valor por defecto nuevo del proveedor, atributo calculado) y el diff no se va tras un apply | Ajustar el código (`lifecycle.ignore_changes` solo con justificación en comentario) o fijar el valor; probar con `terraform plan` |
| **Etapa apagada mal clasificada** | Aparece como drift una raíz de 3 o 5 con recursos parciales | Un destroy interrumpido o un apply parcial dejó recursos: completar el apply o el destroy |

### 3. Resolver

- **Llevar a código (el cambio es bueno):** rama, PR, `pr-plan` en verde y merge. Un plan posterior debe quedar vacío.
- **Revertir (el cambio no es bueno):** `terraform plan` de la raíz y aplicar por el workflow `apply` (dev al merge; qa y prod por promoción). No se aplica a mano en qa ni prod. Antes de aplicar, lee el plan completo: un `replace` puede destruir datos (Cloud SQL, discos).
- **Importar (el recurso existe fuera de Terraform):** bloque `import` en el código y plan; revisa que no proponga reemplazarlo.
- **Prod:** pide revisión de quien aprueba el entorno `prod`; el workflow ya exige revisores.

### 4. Cerrar

1. Ejecuta de nuevo el workflow `drift` (`workflow_dispatch`) y comprueba que la raíz quedó en ✅ o 💤.
2. El issue se actualiza solo; ciérralo a mano si ya no hay raíces con drift, con un comentario: causa, quién y qué se hizo.
3. Si la causa fue un cambio manual repetido, abre un ADR o una tarea para evitarlo (permisos, política de organización).

## Casos particulares

- **`1-org`:** un plan que propone reemplazar `banorte-common-lab` o una carpeta **no se aplica**: detente y escala (ver `stages/1-org/README.md`).
- **`2-security`:** llaves y key rings tienen `prevent_destroy`; si el plan propone destruirlos, algo en el código cambió: no aplicar.
- **Raíz en error por permisos:** el `plan` corre con la cuenta `sa-tf-*` de la etapa; un error 403 suele indicar un rol que se quitó a mano (eso en sí es drift de IAM en `0-bootstrap` o `1-org`).
- **`0-bootstrap`:** fuera de este workflow. Revísalo a mano con `terraform plan` (credenciales de administración) de forma periódica. <!-- TODO: definir la periodicidad de la revisión manual de 0-bootstrap. -->

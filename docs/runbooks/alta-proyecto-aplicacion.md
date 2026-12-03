# Alta de un nuevo proyecto de aplicación

Cómo agregar un proyecto de servicio para una aplicación en la landing zone. Hoy `stages/4-projects` crea **un proyecto de servicio por entorno** (`local.apps` en `main.tf`) y `stages/5-workloads` lo lee por entorno (`app_project_ids[var.environment]`). Este runbook describe lo que el código permite y marca lo que falta.

> **Limitación actual.** Las salidas `app_project_ids` y `app_project_numbers` tienen una sola entrada por entorno (`env_to_app`). Dos proyectos de aplicación en el mismo entorno todavía no caben sin ampliar esas salidas y `5-workloads/envs/<env>/remote_state.tf`. <!-- TODO: decidir el modelo para varias aplicaciones por entorno (una raíz de 5-workloads por aplicación, o un mapa de proyectos); hoy no está definido. -->

## Cuándo usarlo

- Se necesita aislar una aplicación en su propio proyecto (cuota, IAM, presupuesto) dentro de un entorno.
- Se cambia de `project_layout = single` a `full` en `1-org`. **Eso recrea proyectos**: no se hace sin un plan de migración (ver `stages/1-org/README.md`).

## Antes de empezar

- [ ] Nombre de la aplicación y entorno(s) (`dev`, `qa`, `prod`).
- [ ] Etiquetas obligatorias: `app`, `owner`, `cost_center` (`env` y `managed_by` los pone el módulo).
- [ ] Cupo en la cuenta de facturación: está limitada a pocos proyectos vinculados (5 en el laboratorio). Si no hay cupo, el apply falla al vincular la facturación.
- [ ] ID de proyecto libre: los IDs son únicos en todo Google Cloud y un proyecto borrado deja su ID reservado ~30 días. Si el ID está tomado, usa `project_id_suffix` (máx. 6 caracteres).
- [ ] Presupuesto: ¿`enable_budget`? (`budget_amount`, `budget_currency`).
- [ ] Rama nueva desde `main` (las etapas 1 a 5 se aplican por el workflow, no a mano).

## Pasos

1. **Definir el proyecto** en `stages/4-projects/main.tf`: agregar una entrada a `local.apps` con `env`, `project_id` (`banorte-<entorno>-<nombre>`), `folder_id` (carpeta del entorno, de `1-org`) y `host` (proyecto host de Shared VPC, de `host_project_ids`). Todo lo demás recorre `local.apps`: `module.app` (`project-factory`), los permisos sobre el host (`host_iam.tf`), los agentes de servicio (`service_agents.tf`) y los roles de `sa-tf-workloads` (`workloads_iam.tf`).
2. **APIs:** `local.app_apis` ya habilita las de las cargas de la etapa 5. Si la aplicación usa otra, agrégala ahí y habilítala también en el proyecto semilla (`stages/0-bootstrap/README.md`, tabla «APIs del proyecto semilla»): es el proyecto de cuota de todas las etapas.
3. **Shared VPC:** el módulo adjunta el proyecto como servicio del host (`google_compute_shared_vpc_service_project`; requiere `roles/compute.xpnAdmin` para `sa-tf-projects`, que ya lo tiene). No hace falta crear subredes: las da la etapa 3 en el host.
4. **CMEK con `project_layout = full`:** las llaves viven en `banorte-common-security`; pasa la salida `kms_service_agents` a `key_members` de `stages/2-security` (rotación y llaves: [rotacion-llaves.md](rotacion-llaves.md)). Con `single` no hace falta.
5. **Consumir el proyecto** desde `stages/5-workloads/envs/<entorno>` (`remote_state.tf` lee `4-projects`). <!-- TODO: pasos para una aplicación adicional en el mismo entorno (ver la limitación de arriba). -->
6. **PR y revisión:** el check `pr-plan` debe mostrar solo la **creación** del proyecto, sus APIs, el adjunto a Shared VPC y los bindings. Si propone reemplazar un proyecto existente o una carpeta, no se aprueba.
7. **Merge:** `4-projects` se aplica con el entorno `org` de GitHub (con revisores). Verifica en la consola o con `terraform output` que `app_project_ids` incluye el proyecto nuevo.
8. **Cargas:** continúa con `5-workloads` (dev → qa → prod). Lo caro se activa con `enable_<recurso>`, apagado por defecto en dev.

## Verificación

```bash
gcloud projects describe <project_id> --format="value(parent.id,lifecycleState)"
gcloud billing projects describe <project_id> --format="value(billingEnabled)"
gcloud compute shared-vpc get-host-project <project_id>
gcloud services list --enabled --project=<project_id>
```

- El proyecto está `ACTIVE`, en la carpeta esperada, con facturación habilitada y adjunto al host correcto.
- Las etiquetas `env`, `app`, `owner`, `cost_center` y `managed_by = terraform` están presentes (la política `policies/labels.rego` lo exige en el plan).

## Problemas conocidos

| Síntoma | Causa y salida |
|---|---|
| Error al vincular la facturación | Límite de proyectos vinculados de la cuenta. Liberar cupo o pedir aumento de cuota. |
| `project ID already in use` | ID tomado o reservado ~30 días tras un borrado. Usar `project_id_suffix`. |
| `Service account ... does not exist` al dar permisos a un agente | IAM tarda en ver el agente recién creado; la etapa espera 90 s (`time_sleep`). Reintentar el apply. |

## Baja

Los proyectos tienen `deletion_policy = PREVENT` por defecto. Para retirar uno: cambiar a `DELETE`, aplicar, quitarlo de `local.apps` y aplicar de nuevo. Su ID queda reservado ~30 días.

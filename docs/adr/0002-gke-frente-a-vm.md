# 0002 · GKE y VM (MIG): qué se usa para qué

- **Estado:** vigente en el código; el criterio de elección entre ambos queda por confirmar (ver TODO).

## Contexto

Las cargas de `5-workloads` pueden correr en contenedores (GKE, Cloud Run) o en máquinas virtuales (grupo de instancias administrado, MIG). Los dos cuestan y operan distinto, y la organización exige Shielded VM, sin IP públicas en VM y CMEK (`CLAUDE.md`, «Seguridad»).

## Decisión

Conviven ambos, cada uno detrás de su propio módulo:

- **GKE** (`modules/gke`): clúster privado (`enable_private_nodes`), Workload Identity, Binary Authorization, Shielded Nodes con Secure Boot en el pool por defecto. Se enciende con `enable_gke` (apagado en dev; zonal en qa; regional en prod con plan de Backup for GKE). DR: clúster de respaldo en `us-east4` (`enable_dr_cluster`, apagado) y restauración con Backup for GKE.
- **VM en MIG** (`modules/compute-mig`): plantillas con Shielded VM, sin IP pública, tipos acotados (`e2-small` … `e2-standard-4`). Atiende `/vm` en el balanceador global. DR: plan diario de Backup and DR (`modules/backup-dr`).
- **Cloud Run** (`modules/cloud-run`) recibe el tráfico que no coincide con ninguna ruta del balanceador.

GKE y la MIG se activan por separado y no dependen entre sí.

## Alternativas

- **Solo VM.** Simplifica la operación; pierde orquestación, despliegues graduales y el modelo de contenedores. <!-- TODO: confirmar el motivo real. -->
- **Solo GKE (o solo Cloud Run).** No cubre cargas que no se contenedorizan.
- **GKE Autopilot en lugar de Standard.** <!-- TODO: indicar si se evaluó; el módulo gestiona node pools propios. -->

## Consecuencias

- Dos modelos de respaldo y DR distintos (Backup for GKE frente a Backup and DR), con RPO de hasta 24 h para los volúmenes y la VM (respaldo diario; ver el runbook de DR).
- GKE en Shared VPC exige permisos sobre el host (`container.hostServiceAgentUser`, reglas de firewall del plano de control hacia los nodos) y resolución DNS de `gcr.io` y `pkg.dev` hacia `restricted.googleapis.com` para que los nodos se registren.
- GKE es de los recursos caros: por defecto `false` en dev.
- **TODO:** escribir el criterio para decidir si una aplicación va a GKE, a VM o a Cloud Run (por ejemplo, contenedorizable o no, requisitos de SO, equipo operativo).

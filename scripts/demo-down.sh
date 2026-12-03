#!/usr/bin/env bash
# Baja la demo de un entorno destruyendo, en orden inverso a demo-up.sh:
#   1. 5-workloads/envs/<entorno>
#   2. 3-networks/envs/<entorno>      (tras una pausa: Cloud SQL tarda en liberar los servicios privados)
#   3. 3-networks/onprem-sim          (compartido)
#   4. 3-networks/hub                 (compartido)
# Muestra el plan de destrucción de cada raíz y pide confirmación. Las raíces compartidas exigen
# escribir su nombre: las usan todos los entornos. 4-projects y los módulos de 0 a 2 no se tocan.
#
# Uso: scripts/demo-down.sh <dev|qa|prod> [--keep-shared] [--dry-run]
#   --keep-shared  deja el hub y onprem-sim (para bajar solo el entorno).
#   --dry-run      no llama a terraform: solo imprime los pasos (también DEMO_DRY_RUN=1).
#
# Variables: STATE_BUCKET, GCP_SEED_PROJECT, GCP_ORG_ID (como demo-up.sh) y
# DEMO_PAUSE_SECONDS (por defecto 240) para la pausa antes de destruir la red.
#
# En qa y prod, deletion_protection = true (Cloud SQL, GKE) y deletion_policy = PREVENT impiden
# destruir: hay que apagarlos antes. Al terminar, ejecuta scripts/check-orphans.sh.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_demo-lib.sh"

usage() { sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed '$d;s/^# \{0,1\}//'; exit "${1:-2}"; }

ENVIRONMENT="" KEEP_SHARED=0
for arg in "$@"; do
  case "$arg" in
    --keep-shared) KEEP_SHARED=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h | --help) usage 0 ;;
    -*) echo "Opción desconocida: $arg" >&2; usage ;;
    *) [ -z "$ENVIRONMENT" ] || usage; ENVIRONMENT="$arg" ;;
  esac
done
[ -n "$ENVIRONMENT" ] || usage
check_environment "$ENVIRONMENT"
PAUSE="${DEMO_PAUSE_SECONDS:-240}"
[[ "$PAUSE" =~ ^[0-9]+$ ]] || die "DEMO_PAUSE_SECONDS debe ser un número entero."

setup
SHARED_ROOTS="3-networks/onprem-sim 3-networks/hub"
log "Demo DOWN · entorno: $ENVIRONMENT · raíces compartidas: $([ $KEEP_SHARED = 1 ] && echo 'se conservan' || echo 'se destruyen')"
[ "$ENVIRONMENT" = dev ] || warn "En $ENVIRONMENT, deletion_protection y deletion_policy pueden impedir el destroy."

run_root "5-workloads/envs/$ENVIRONMENT" "5-workloads/$ENVIRONMENT" destroy "$ENVIRONMENT"

if [ "$DRY_RUN" = 1 ]; then
  info "[dry-run] sleep $PAUSE   # espera a que Cloud SQL libere la conexión de servicios privados"
else
  log "Esperando ${PAUSE}s a que se liberen los servicios privados de Cloud SQL"
  sleep "$PAUSE"
fi
run_root "3-networks/envs/$ENVIRONMENT" "3-networks/$ENVIRONMENT" destroy "$ENVIRONMENT"

if [ "$KEEP_SHARED" = 0 ]; then
  warn "A partir de aquí se destruye lo que usan TODOS los entornos (VPN, NCC, DNS, política de firewall)."
  run_root 3-networks/onprem-sim 3-networks/onprem-sim destroy -
  run_root 3-networks/hub 3-networks/hub destroy -
fi

log "Demo DOWN lista. Comprueba que no queda nada que cobre: scripts/check-orphans.sh"

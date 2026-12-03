#!/usr/bin/env bash
# Levanta la demo de un entorno aplicando, en orden:
#   1. 3-networks/hub
#   2. 3-networks/onprem-sim
#   3. 3-networks/envs/<entorno>
#   4. 5-workloads/envs/<entorno>   (con demo.tfvars)
# Muestra el plan de cada raíz y pide confirmación antes de cada apply. Mide el tiempo total.
#
# Uso: scripts/demo-up.sh <dev|qa|prod> [--with-ids] [--with-filestore] [--dry-run]
#   --with-ids        enciende Cloud IDS (enable_cloud_ids = true). Solo existe en prod; cuesta por hora.
#   --with-filestore  enciende Filestore (enable_filestore = true). Mínimo 1 TiB: caro.
#   --dry-run         no llama a terraform: solo imprime los pasos (también DEMO_DRY_RUN=1).
#
# Requiere STATE_BUCKET, GCP_SEED_PROJECT y GCP_ORG_ID en el entorno, y credenciales de GCP con
# permisos sobre las cuatro raíces (gcloud auth application-default login o una cuenta sa-tf-*).
#
# No enciende la conexión del hub con onprem-sim (connect_onprem_sim / create_tunnels): eso es un
# cambio de valores por defecto en dos pasadas, descrito en stages/3-networks/README.md.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/_demo-lib.sh"

usage() { sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed '$d;s/^# \{0,1\}//'; exit "${1:-2}"; }

ENVIRONMENT="" WITH_IDS=0 WITH_FILESTORE=0
for arg in "$@"; do
  case "$arg" in
    --with-ids) WITH_IDS=1 ;;
    --with-filestore) WITH_FILESTORE=1 ;;
    --dry-run) DRY_RUN=1 ;;
    -h | --help) usage 0 ;;
    -*) echo "Opción desconocida: $arg" >&2; usage ;;
    *) [ -z "$ENVIRONMENT" ] || usage; ENVIRONMENT="$arg" ;;
  esac
done
[ -n "$ENVIRONMENT" ] || usage
check_environment "$ENVIRONMENT"
if [ "$WITH_IDS" = 1 ] && [ "$ENVIRONMENT" != prod ]; then
  die "--with-ids solo aplica a prod: enable_cloud_ids existe únicamente en stages/3-networks/envs/prod."
fi

setup
log "Demo UP · entorno: $ENVIRONMENT · Cloud IDS: $([ $WITH_IDS = 1 ] && echo sí || echo no) · Filestore: $([ $WITH_FILESTORE = 1 ] && echo sí || echo no)"

NET_VARS=() WL_VARS=()
[ "$WITH_IDS" = 0 ] || NET_VARS+=(-var=enable_cloud_ids=true)
[ "$WITH_FILESTORE" = 0 ] || WL_VARS+=(-var=enable_filestore=true)

run_root 3-networks/hub 3-networks/hub apply -
run_root 3-networks/onprem-sim 3-networks/onprem-sim apply -
run_root "3-networks/envs/$ENVIRONMENT" "3-networks/$ENVIRONMENT" apply "$ENVIRONMENT" ${NET_VARS[@]+"${NET_VARS[@]}"}
run_root "5-workloads/envs/$ENVIRONMENT" "5-workloads/$ENVIRONMENT" apply "$ENVIRONMENT" ${WL_VARS[@]+"${WL_VARS[@]}"}

log "Demo UP lista. Cuando termines: scripts/demo-down.sh $ENVIRONMENT y scripts/check-orphans.sh"

#!/usr/bin/env bash
# Lista en la organización los recursos que cobran por hora y termina con error si hay alguno.
# Sirve para comprobar que, tras demo-down.sh, no queda nada encendido.
#
# Usa `gcloud asset search-all-resources` sobre la organización y busca estos tipos:
#   instancias de VM, clústeres de GKE, instancias de Cloud SQL y de Redis (Memorystore),
#   instancias de Filestore, túneles VPN, gateways NAT (configurados en los Cloud Router),
#   endpoints de Cloud IDS, reglas de reenvío (regionales y globales) y direcciones IP reservadas
#   (regionales y globales).
#
# Uso: scripts/check-orphans.sh [--org <id>] [--ignore <regex>] [--dry-run]
#   --org <id>       ID numérico de la organización (por defecto, $GCP_ORG_ID).
#   --ignore <regex> nombres (de recurso) que se ignoran. Por defecto: ORPHANS_IGNORE, o
#                    'net-managed-range' (rango de servicios privados: no cobra).
#   --dry-run        solo imprime el comando de gcloud.
#
# Variables: GCP_ORG_ID; GCP_SEED_PROJECT (proyecto de cuota de la consulta, opcional pero
# recomendable); ORPHANS_IGNORE.
#
# Códigos de salida: 0 sin recursos que cobran; 1 hay recursos; 2 error al consultar o de uso.
# Nota: el índice de Cloud Asset tarda unos minutos en reflejar los borrados; si acabas de
# destruir, espera 5 minutos y repite antes de dar un resultado por bueno.
set -euo pipefail

usage() { sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed '$d;s/^# \{0,1\}//'; exit "${1:-2}"; }

ORG="${GCP_ORG_ID:-}" IGNORE="${ORPHANS_IGNORE:-net-managed-range}" DRY_RUN="${DEMO_DRY_RUN:-0}"
while [ $# -gt 0 ]; do
  case "$1" in
    --org) ORG="${2:?Falta el ID de la organización}"; shift 2 ;;
    --ignore) IGNORE="${2:?Falta la expresión regular}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h | --help) usage 0 ;;
    *) echo "Opción desconocida: $1" >&2; usage ;;
  esac
done

if [ -z "$ORG" ]; then
  [ "$DRY_RUN" = 1 ] || { echo "ERROR: define GCP_ORG_ID o usa --org <id>." >&2; exit 2; }
  ORG="<GCP_ORG_ID>"
fi
[[ "$ORG" =~ ^[0-9]+$ || "$DRY_RUN" = 1 ]] || { echo "ERROR: el ID de organización debe ser numérico." >&2; exit 2; }

TYPES=(
  compute.googleapis.com/Instance
  container.googleapis.com/Cluster
  sqladmin.googleapis.com/Instance
  redis.googleapis.com/Instance
  file.googleapis.com/Instance
  compute.googleapis.com/VpnTunnel
  compute.googleapis.com/Router        # aloja los gateways NAT: se revisan abajo
  ids.googleapis.com/Endpoint
  compute.googleapis.com/ForwardingRule
  compute.googleapis.com/GlobalForwardingRule
  compute.googleapis.com/Address
  compute.googleapis.com/GlobalAddress
)
TYPES_CSV="$(IFS=,; echo "${TYPES[*]}")"

CMD=(gcloud asset search-all-resources --scope="organizations/$ORG" --asset-types="$TYPES_CSV"
  --page-size=500 --format='value(assetType,name,state)')
[ -z "${GCP_SEED_PROJECT:-}" ] || CMD+=(--billing-project="$GCP_SEED_PROJECT")

if [ "$DRY_RUN" = 1 ]; then
  echo "[dry-run] ${CMD[*]}"
  echo "[dry-run] por cada Cloud Router: gcloud compute routers describe <router> --region <región> --project <proyecto> --format='value(nats[].name)'"
  echo "[dry-run] se ignoran los nombres que coincidan con: $IGNORE"
  exit 0
fi

command -v gcloud >/dev/null || { echo "ERROR: gcloud no está en el PATH." >&2; exit 2; }

OUT="$(mktemp)" ERR="$(mktemp)"
trap 'rm -f "$OUT" "$ERR"' EXIT
# Un fallo de la consulta (permisos, API) no es «sin recursos»: se corta con código 2.
if ! "${CMD[@]}" >"$OUT" 2>"$ERR"; then
  cat "$ERR" >&2
  echo "ERROR: no se pudo consultar Cloud Asset (se necesita roles/cloudasset.viewer en la organización y la API cloudasset.googleapis.com en el proyecto de cuota)." >&2
  exit 2
fi

FOUND=0
printf '%-44s %-14s %-32s %s\n' TIPO PROYECTO RECURSO ESTADO

# nombre completo -> proyecto y nombre corto.
#   //compute.googleapis.com/projects/<proyecto>/regions/<región>/routers/<nombre>
project_of() { sed -n 's#.*/projects/\([^/]*\)/.*#\1#p' <<<"$1"; }
short_of() { sed 's#.*/##' <<<"$1"; }
region_of() { sed -n 's#.*/regions/\([^/]*\)/.*#\1#p' <<<"$1"; }

while IFS=$'\t' read -r type name state; do
  [ -n "$type" ] || continue
  if [ -n "$IGNORE" ] && [[ "$name" =~ $IGNORE ]]; then continue; fi
  short="$(short_of "$name")" project="$(project_of "$name")"

  if [ "$type" = compute.googleapis.com/Router ]; then
    # Un Cloud Router no cobra; sí los gateways NAT que lleva.
    region="$(region_of "$name")" nats=""
    if ! nats="$(gcloud compute routers describe "$short" --region "$region" --project "$project" \
      --format='value(nats[].name)' 2>/dev/null)"; then
      nats="(no se pudo leer)"
    fi
    [ -n "$nats" ] || continue
    type="cloud-nat (en Cloud Router)"
    short="$short → $nats"
  fi

  FOUND=$((FOUND + 1))
  printf '%-44s %-14s %-32s %s\n' "$type" "$project" "$short" "${state:--}"
done <"$OUT"

echo
if [ "$FOUND" -gt 0 ]; then
  echo "Se encontraron $FOUND recursos que cobran por hora." >&2
  exit 1
fi
echo "Sin recursos que cobren por hora."

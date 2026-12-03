#!/usr/bin/env bash
# Funciones comunes de demo-up.sh y demo-down.sh. No se ejecuta directamente: se carga con `source`.
#
# Variables de entorno (las mismas que usa el CI):
#   STATE_BUCKET       bucket de estado del proyecto semilla       -> TF_VAR_state_bucket
#   GCP_SEED_PROJECT   ID del proyecto semilla                     -> TF_VAR_seed_project_id
#   GCP_ORG_ID         ID numérico de la organización              -> TF_VAR_org_id
#   DEMO_DRY_RUN=1     (o --dry-run) solo muestra lo que haría, sin llamar a terraform
#
# CLAUDE.md prohíbe que el asistente ejecute apply o destroy; estos scripts los ejecuta una persona.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN="${DEMO_DRY_RUN:-0}"
STEPS=()      # "<raíz>|<resultado>|<segundos>"
WORK_DIR=""
START_SECONDS=$SECONDS

log()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[33mAVISO: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

fmt_time() { printf '%dm%02ds' $(($1 / 60)) $(($1 % 60)); }

# Resumen con el tiempo total; se ejecuta siempre al salir (también si se aborta o falla).
finish() {
  local rc=$?
  [ -n "$WORK_DIR" ] && rm -rf "$WORK_DIR"   # los planes pueden contener valores sensibles
  if [ "${#STEPS[@]}" -gt 0 ]; then
    log "Resumen"
    local s root result secs
    for s in "${STEPS[@]}"; do
      IFS='|' read -r root result secs <<<"$s"
      printf '    %-34s %-12s %s\n' "$root" "$result" "$(fmt_time "$secs")"
    done
  fi
  printf '\nTiempo total: %s\n' "$(fmt_time $((SECONDS - START_SECONDS)))"
  [ "$rc" -eq 0 ] || printf 'Terminó con código %d.\n' "$rc" >&2
}

# Comprueba herramientas y variables. En dry-run, lo que falte se sustituye por un marcador.
setup() {
  trap finish EXIT
  if [ "$DRY_RUN" = 1 ]; then
    warn "Modo dry-run: no se llama a terraform ni se pide confirmación."
  else
    command -v terraform >/dev/null || die "terraform no está en el PATH."
  fi
  local name
  for name in STATE_BUCKET GCP_SEED_PROJECT GCP_ORG_ID; do
    if [ -z "${!name:-}" ]; then
      [ "$DRY_RUN" = 1 ] || die "Falta la variable de entorno $name."
      printf -v "$name" '%s' "<$name>"
    fi
  done
  export TF_VAR_state_bucket="$STATE_BUCKET" TF_VAR_seed_project_id="$GCP_SEED_PROJECT" TF_VAR_org_id="$GCP_ORG_ID"
  WORK_DIR="$(mktemp -d)"
}

check_environment() {
  case "${1:-}" in dev | qa | prod) ;; *) die "El entorno debe ser dev, qa o prod (recibido: '${1:-}')." ;; esac
}

# confirm "pregunta" -> 0 si la respuesta es sí. En dry-run responde sí sin preguntar.
confirm() {
  [ "$DRY_RUN" = 1 ] && return 0
  local answer
  read -r -p "$1 [s/N] " answer </dev/tty || return 1
  case "$answer" in s | S | si | SI | y | Y | yes) return 0 ;; *) return 1 ;; esac
}

# confirm_word "pregunta" palabra -> exige escribir la palabra (para raíces compartidas).
confirm_word() {
  [ "$DRY_RUN" = 1 ] && return 0
  local answer
  read -r -p "$1 Escribe '$2' para continuar: " answer </dev/tty || return 1
  [ "$answer" = "$2" ]
}

# tf <dir> args... : ejecuta terraform en la raíz, o solo lo imprime en dry-run.
tf() {
  local dir="$1"
  shift
  if [ "$DRY_RUN" = 1 ]; then
    info "[dry-run] terraform -chdir=${dir#"$REPO_ROOT"/} $*"
    return 0
  fi
  terraform -chdir="$dir" "$@"
}

# run_root <raíz> <prefijo> <modo> <entorno|-> [-var ...]
#   modo: apply | destroy. Hace init, plan (se muestra completo), confirma y aplica el plan guardado.
#   Devuelve 0 si se aplicó o no había cambios; aborta el script si se rechaza o falla.
run_root() {
  local root="$1" prefix="$2" mode="$3" env_name="$4"
  shift 4
  local dir="$REPO_ROOT/stages/$root" t0=$SECONDS plan="$WORK_DIR/plan.tfplan" rc=0 result
  local args=(-input=false -lock-timeout=5m)
  local confirm_msg word=""

  [ -d "$dir" ] || die "No existe stages/$root."
  if [ "$env_name" = "-" ]; then unset TF_VAR_environment; else export TF_VAR_environment="$env_name"; fi

  # demo.tfvars solo existe en algunas raíces (hoy, 5-workloads/envs/<env>). También se usa al
  # destruir: la configuración debe ser la misma con la que se aplicó.
  [ ! -f "$dir/demo.tfvars" ] || args+=(-var-file=demo.tfvars)
  [ "$mode" != destroy ] || args+=(-destroy)

  log "[$mode] stages/$root"
  tf "$dir" init -input=false -reconfigure -backend-config="bucket=$STATE_BUCKET" -backend-config="prefix=$prefix"
  # -detailed-exitcode: 0 sin cambios, 1 error, 2 hay cambios.
  if [ "$DRY_RUN" = 1 ]; then
    info "[dry-run] terraform -chdir=${dir#"$REPO_ROOT"/} plan ${args[*]} $* -detailed-exitcode -out=<plan>"
    STEPS+=("$root|dry-run|$((SECONDS - t0))")
    return 0
  fi
  terraform -chdir="$dir" plan "${args[@]}" "$@" -detailed-exitcode -out="$plan" || rc=$?
  case "$rc" in
    0) info "Sin cambios: no hay nada que $mode."; STEPS+=("$root|sin cambios|$((SECONDS - t0))"); return 0 ;;
    2) ;;
    *) STEPS+=("$root|ERROR en plan|$((SECONDS - t0))"); die "terraform plan falló en stages/$root." ;;
  esac

  if [ "$mode" = destroy ]; then confirm_msg="¿Destruir stages/$root con el plan de arriba?"; else confirm_msg="¿Aplicar stages/$root con el plan de arriba?"; fi
  if [ -n "${SHARED_ROOTS:-}" ] && [[ " $SHARED_ROOTS " == *" $root "* ]]; then
    warn "stages/$root es compartido por todos los entornos."
    confirm_word "$confirm_msg" "$(basename "$root")" || { STEPS+=("$root|cancelado|$((SECONDS - t0))"); die "Cancelado por la persona usuaria."; }
  else
    confirm "$confirm_msg" || { STEPS+=("$root|cancelado|$((SECONDS - t0))"); die "Cancelado por la persona usuaria."; }
  fi

  if terraform -chdir="$dir" apply -input=false -lock-timeout=5m "$plan"; then
    if [ "$mode" = destroy ]; then result="destruido"; else result="aplicado"; fi
    STEPS+=("$root|$result|$((SECONDS - t0))")
  else
    STEPS+=("$root|ERROR en $mode|$((SECONDS - t0))")
    die "terraform $mode falló en stages/$root."
  fi
  rm -f "$plan"
}

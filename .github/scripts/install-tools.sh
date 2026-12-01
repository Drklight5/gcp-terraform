#!/usr/bin/env bash
# Instala versiones fijas de las herramientas de CI, verificando su sha256.
# Uso: install-tools.sh conftest infracost
# Al subir una versión, copiar el sha256 publicado en su release de GitHub.
set -euo pipefail

bin_dir="${RUNNER_TEMP:?}/bin"
mkdir -p "$bin_dir"

fetch() { # url sha256 archivo_dentro_del_tar nombre_final
  local tmp
  tmp="$(mktemp -d)"
  curl --fail --silent --show-error --location --retry 3 --output "$tmp/pkg.tar.gz" "$1"
  echo "$2  $tmp/pkg.tar.gz" | sha256sum --check --quiet
  tar -xzf "$tmp/pkg.tar.gz" -C "$tmp" "$3"
  install -m 0755 "$tmp/$3" "$bin_dir/$4"
  rm -rf "$tmp"
}

for tool in "$@"; do
  case "$tool" in
    conftest)
      fetch "https://github.com/open-policy-agent/conftest/releases/download/v0.71.1/conftest_0.71.1_Linux_x86_64.tar.gz" \
        c3f6b2a753bd56e377a1e51a95ae3e057f926f2e9139f7d5b5dfbbaf810f7985 conftest conftest
      ;;
    infracost)
      fetch "https://github.com/infracost/infracost/releases/download/v0.10.51/infracost-linux-amd64.tar.gz" \
        aa4a308eb24ad8e177780cea015a7501bfd511ed1e658e1bd9a6c1f55c2334b5 infracost-linux-amd64 infracost
      ;;
    *)
      echo "Herramienta desconocida: $tool" >&2
      exit 1
      ;;
  esac
done

echo "$bin_dir" >>"${GITHUB_PATH:?}"

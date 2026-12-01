"""Exige que una raíz de Terraform declare su backend gcs. Falla cerrado.

Terraform solo lee los .tf de la carpeta donde se ejecuta: el backend.tf de la
etapa no sirve a envs/<entorno>, hub ni onprem-sim. Sin el bloque, `init` no
falla y el estado queda en el runner, que se borra al terminar el job.

Uso: python check_backend.py <carpeta>
"""

import re
import sys

from detect_targets import _code, read_worktree

# `backend "gcs"` es el bloque; `backend = "gcs"` (terraform_remote_state) no cuenta.
_GCS_BACKEND = re.compile(r"^[ \t]*backend[ \t]+\"gcs\"", re.M)


def has_gcs_backend(files):
    """`files` es {nombre: contenido} de los .tf de la carpeta."""
    return bool(_GCS_BACKEND.search(_code(files)))


def main(argv):
    if len(argv) != 1:
        print("Uso: python check_backend.py <carpeta>", file=sys.stderr)
        return 2
    directory = argv[0]
    if has_gcs_backend(read_worktree(directory)):
        return 0
    # Empieza con "Error:" para que report.py lo incluya en el comentario del PR.
    print(
        f'Error: {directory} no declara backend "gcs"; agrega en esa carpeta un backend.tf '
        'con terraform { backend "gcs" {} } en varias líneas.'
    )
    return 1


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv[1:]))

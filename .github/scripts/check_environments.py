"""Comprueba que los entornos de GitHub exigen revisores. Falla cerrado.

Si un job referencia un entorno que no existe, GitHub lo crea sin protección;
por eso se verifica antes de aplicar.

Uso: GITHUB_REPOSITORY=<owner>/<repo> GH_TOKEN=... python check_environments.py org prod
"""

import json
import os
import subprocess
import sys


def problem(name, environment):
    """Motivo por el que no se puede aplicar con el entorno, o None."""
    if environment is None:
        return f"el entorno '{name}' no existe o no se pudo consultar"
    for rule in environment.get("protection_rules") or []:
        if rule.get("type") == "required_reviewers" and rule.get("reviewers"):
            return None
    return f"el entorno '{name}' no tiene revisores obligatorios"


def fetch(repository, name):
    result = subprocess.run(
        ["gh", "api", f"repos/{repository}/environments/{name}"],
        capture_output=True,
        encoding="utf-8",
    )
    if result.returncode != 0:
        print(result.stderr.strip(), file=sys.stderr)
        return None
    return json.loads(result.stdout)


def main(names):
    repository = os.environ["GITHUB_REPOSITORY"]
    problems = [found for name in names if (found := problem(name, fetch(repository, name)))]
    for found in problems:
        print(f"::error::No se aplica: {found}. Ver .github/workflows/README.md.")
    if names and not problems:
        print(f"Entornos con revisores obligatorios: {', '.join(names)}.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

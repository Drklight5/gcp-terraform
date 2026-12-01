"""Enmascara la cuenta de facturación, el ID de la organización y los correos.

El repositorio es público: todo texto que vaya a un log o a un comentario pasa
por aquí. Los valores exactos se leen de MASK_BILLING_ACCOUNT y MASK_ORG_ID;
además se enmascaran por patrón, y también todo correo (usuarios y grupos de
iam_groups, que aparecen en los ID de los bindings IAM). Se exceptúan los de
cuentas de servicio (*.gserviceaccount.com), que no son personales.

Uso: python mask.py [archivo ...]
Sin argumentos filtra la entrada estándar línea por línea, para seguir en vivo
la salida de un comando: comando 2>&1 | python3 -u mask.py
"""

import os
import re
import sys

BILLING = "[BILLING_ACCOUNT]"
ORG = "[ORG_ID]"
EMAIL = "[EMAIL]"

_PATTERNS = [
    # usuario@dominio, salvo cuentas de servicio.
    (re.compile(r"(?<![\w.+-])[\w.+-]+@(?!(?:[\w-]+\.)*gserviceaccount\.com(?![\w-]|\.[\w-]))[\w-]+(?:\.[\w-]+)+"), EMAIL),
    # XXXXXX-XXXXXX-XXXXXX
    (re.compile(r"(?<![0-9A-Za-z])(?:[0-9A-F]{6}-){2}[0-9A-F]{6}(?![0-9A-Za-z])", re.I), BILLING),
    (re.compile(r"(billingAccounts/)(?!\[)[^/\s\"'`\\]+"), r"\1" + BILLING),
    (re.compile(r"(organizations/)[0-9]+"), r"\1" + ORG),
    # org_id = "123", "org_id": "123", organization:123
    (re.compile(r"((?:org_id|organization_id|organization)[\"']?\s*[=:]\s*[\"']?)[0-9]{6,}", re.I), r"\1" + ORG),
]


def _secret_values(env):
    for name, placeholder, prefix in (
        ("MASK_BILLING_ACCOUNT", BILLING, "billingAccounts/"),
        ("MASK_ORG_ID", ORG, "organizations/"),
    ):
        value = env.get(name, "").strip()
        if value.startswith(prefix):
            value = value[len(prefix):]
        # Un valor muy corto reemplazaría texto sin relación.
        if len(value) >= 6:
            yield value, placeholder


def mask(text, env=None):
    env = os.environ if env is None else env
    for value, placeholder in _secret_values(env):
        text = re.sub(re.escape(value), lambda _, p=placeholder: p, text, flags=re.I)
    for pattern, replacement in _PATTERNS:
        text = pattern.sub(replacement, text)
    return text


def main(paths):
    sys.stdout.reconfigure(encoding="utf-8")
    if not paths:
        sys.stdin.reconfigure(encoding="utf-8", errors="replace")
        for line in sys.stdin:
            sys.stdout.write(mask(line))
            sys.stdout.flush()
        return
    for path in paths:
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                sys.stdout.write(mask(handle.read()))
        except FileNotFoundError:
            print(f"(sin salida: {os.path.basename(path)})")


if __name__ == "__main__":
    main(sys.argv[1:])

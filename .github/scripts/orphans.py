"""Busca recursos huérfanos del entorno dev tras un destroy.

  gcloud asset search-all-resources --scope=organizations/<id> --format=json | \
      python orphans.py [--ignore-types <regex>] [--ignore-names <regex>]

Lee de la entrada estándar el JSON de `gcloud asset search-all-resources` y lista los
recursos que siguen existiendo y son de dev: su nombre contiene `banorte-dev-` o tienen la
etiqueta env=dev. Los que deben quedar arriba (el proyecto de 4-projects, las APIs
habilitadas, las zonas DNS de dev que crea el hub) se descartan con --ignore-*. Imprime
solo el tipo y el nombre corto, sin la ruta del proyecto (el repositorio es público), y sale
con 1 si queda algún huérfano.
"""

import argparse
import json
import re
import sys

from mask import mask

DEV_NAME = "banorte-dev-"


def short_name(asset):
    name = asset.get("displayName") or asset.get("name", "")
    return name.rsplit("/", 1)[-1]


def is_dev(asset):
    labels = asset.get("labels") or {}
    return DEV_NAME in asset.get("name", "") or DEV_NAME in (asset.get("displayName") or "") or labels.get("env") == "dev"


def orphans(assets, ignore_types="", ignore_names=""):
    types = re.compile(ignore_types) if ignore_types else None
    names = re.compile(ignore_names) if ignore_names else None
    found = []
    for asset in assets:
        if not is_dev(asset):
            continue
        if types and types.search(asset.get("assetType", "")):
            continue
        if names and names.search(short_name(asset)):
            continue
        found.append((asset.get("assetType", "?"), short_name(asset)))
    return sorted(set(found))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ignore-types", default="")
    parser.add_argument("--ignore-names", default="")
    args = parser.parse_args()

    raw = sys.stdin.read().strip()
    assets = json.loads(raw) if raw else []
    found = orphans(assets, args.ignore_types, args.ignore_names)
    print(f"Recursos de dev que siguen en pie: {len(found)}")
    for asset_type, name in found:
        print(mask(f"- {asset_type}  {name}"))
    if found:
        print("::error::Quedaron recursos de dev tras el destroy (ver la lista).")
    sys.exit(1 if found else 0)


if __name__ == "__main__":
    main()

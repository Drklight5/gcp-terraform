"""Calcula qué raíces de Terraform planificar o aplicar.

  Plan de un PR:   --base <sha> --head <sha> --out detect.json
  Apply de merge:  --apply merge --base <sha> --head <sha> --out detect.json
  Promoción:       --apply promote --stage <etapa> --env <qa|prod> --out detect.json
  Todas:           --all [--include-onprem-sim] --out detect.json   (drift, entornos efímeros)

Se ejecuta en la raíz del repositorio, con el árbol de trabajo en el código a
planificar. Escribe `targets` y `count` en GITHUB_OUTPUT; con --apply, además
`selected`, `environment` y `required_environments`.
"""

import argparse
import json
import os
import posixpath
import re
import subprocess

# 0-bootstrap queda fuera a propósito: se aplica a mano.
# etapa -> (variable del repositorio con la cuenta de servicio, tiene entornos)
STAGES = {
    "1-org": ("SA_TF_ORG", False),
    "2-security": ("SA_TF_SECURITY", False),
    "3-networks": ("SA_TF_NETWORKS", True),
    "4-projects": ("SA_TF_PROJECTS", False),
    "5-workloads": ("SA_TF_WORKLOAD", True),
}
ENVIRONMENTS = ("dev", "qa", "prod")
# Raíces fuera de envs/, comunes a todos los entornos, en orden de despliegue.
SHARED_ROOTS = {"3-networks": ("hub", "onprem-sim")}
PROMOTABLE = tuple(stage for stage, (_, has_envs) in STAGES.items() if has_envs)
# Etapas sin envs/: se aplican con el entorno de GitHub `org`.
ORG_STAGES = tuple(stage for stage, (_, has_envs) in STAGES.items() if not has_envs)

_COMMENTS = re.compile(r"/\*.*?\*/|^[ \t]*(?:#|//)[^\n]*", re.S | re.M)
_RESOURCES = re.compile(r"^[ \t]*(?:resource|module)[ \t]+\"", re.M)
_LOCAL_SOURCE = re.compile(r"^[ \t]*source[ \t]*=[ \t]*\"(\.\.?/[^\"]*)\"", re.M)


def is_relevant(parts):
    """Descarta archivos que no cambian el plan."""
    name = parts[-1]
    if name == ".gitkeep" or name.endswith((".md", ".example", ".tftest.hcl")):
        return False
    return not {"tests", "examples"} & set(parts[:-1])


def units(stage):
    """Raíces de una etapa en orden de despliegue. None es la etapa misma."""
    if not STAGES[stage][1]:
        return (None,)
    return SHARED_ROOTS.get(stage, ()) + ENVIRONMENTS


def classify(paths):
    """Devuelve (raíces tocadas, módulos tocados) a partir de rutas modificadas."""
    roots, modules = set(), set()
    for path in paths:
        parts = path.split("/")
        if len(parts) < 3 or not is_relevant(parts[2:]):
            continue
        top, name = parts[0], parts[1]
        if top == "modules":
            modules.add(f"modules/{name}")
        elif top == "stages" and name in STAGES:
            if not STAGES[name][1]:
                roots.add((name, None))
            elif parts[2] == "envs":
                if len(parts) > 4 and parts[3] in ENVIRONMENTS:
                    roots.add((name, parts[3]))
            elif len(parts) > 3 and parts[2] in SHARED_ROOTS.get(name, ()):
                roots.add((name, parts[2]))
            else:
                # Archivo común de la etapa: afecta a todas sus raíces.
                roots.update((name, unit) for unit in units(name))
    return roots, modules


def root_dir(stage, unit):
    if unit is None:
        return f"stages/{stage}"
    folder = "envs/" if unit in ENVIRONMENTS else ""
    return f"stages/{stage}/{folder}{unit}"


def root_name(stage, unit):
    return f"{stage}/{unit}" if unit else stage


def _target(stage, unit):
    name = root_name(stage, unit)
    return {
        "target": name,
        "slug": name.replace("/", "-"),
        "dir": root_dir(stage, unit),
        "prefix": name,
        "environment": unit if unit in ENVIRONMENTS else "",
        "sa_var": STAGES[stage][0],
    }


def _code(files):
    return _COMMENTS.sub("", "\n".join(files.values()))


def has_resources(files):
    return bool(_RESOURCES.search(_code(files)))


def module_closure(directory, read_dir):
    """Directorios de módulos locales que usa `directory`, incluso indirectamente."""
    seen, pending = set(), [directory]
    while pending:
        current = pending.pop()
        for source in _LOCAL_SOURCE.findall(_code(read_dir(current))):
            target = posixpath.normpath(posixpath.join(current, source))
            if target not in seen:
                seen.add(target)
                pending.append(target)
    return seen


def detect(changed, read_head, read_base):
    """`read_head` y `read_base` devuelven {nombre: contenido} de los .tf de un directorio."""
    roots, modules = classify(changed)
    if modules:
        for stage in STAGES:
            for unit in units(stage):
                directory = root_dir(stage, unit)
                used = module_closure(directory, read_head) | module_closure(directory, read_base)
                if used & modules:
                    roots.add((stage, unit))

    targets, skipped = [], []
    for stage, unit in sorted(roots, key=lambda r: (r[0], units(r[0]).index(r[1]))):
        directory = root_dir(stage, unit)
        name = root_name(stage, unit)
        head, base = read_head(directory), read_base(directory)
        if not has_resources(head) and not has_resources(base):
            skipped.append({"target": name, "reason": "todavía no tiene recursos"})
        elif not head:
            skipped.append({"target": name, "reason": "se eliminaron sus archivos .tf: revisar a mano qué se destruiría"})
        else:
            # Si perdió todos sus recursos se planifica: el plan muestra los borrados.
            targets.append(_target(stage, unit))
    return targets, skipped


def for_merge(targets):
    """Al hacer merge no se aplican qa ni prod: se promueven a mano."""
    return [t for t in targets if t["environment"] in ("", "dev")]


def promote(stage, env, read_head):
    """Raíces de una promoción: las compartidas de la etapa y envs/<env>."""
    if stage not in PROMOTABLE:
        raise ValueError(f"La etapa {stage} no se promueve; opciones: {', '.join(PROMOTABLE)}.")
    if env not in ENVIRONMENTS[1:]:
        raise ValueError(f"Solo se promueve a qa o prod, no a {env}.")
    targets, skipped = [], []
    for unit in units(stage):
        # onprem-sim es de demo: solo se aplica en el flujo de dev.
        if unit == "onprem-sim" or (unit in ENVIRONMENTS and unit != env):
            continue
        if has_resources(read_head(root_dir(stage, unit))):
            targets.append(_target(stage, unit))
        else:
            skipped.append({"target": root_name(stage, unit), "reason": "todavía no tiene recursos"})
    return targets, skipped


def every_root(read_head, include_onprem_sim=False):
    """Todas las raíces con recursos, en orden de despliegue (para la detección de deriva)."""
    targets, skipped = [], []
    for stage in STAGES:
        for unit in units(stage):
            # onprem-sim es de demo: solo cuenta si está activo (ENABLE_ONPREM_SIM).
            if unit == "onprem-sim" and not include_onprem_sim:
                continue
            if has_resources(read_head(root_dir(stage, unit))):
                targets.append(_target(stage, unit))
            else:
                skipped.append({"target": root_name(stage, unit), "reason": "todavía no tiene recursos"})
    return targets, skipped


def required_environments(targets, env):
    """Entornos de GitHub que deben exigir revisores antes de aplicar."""
    required = []
    if any(t["target"] in ORG_STAGES for t in targets):
        required.append("org")
    if env == "prod" and targets:
        required.append("prod")
    return required


def _git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, encoding="utf-8").stdout


def read_worktree(directory):
    if not os.path.isdir(directory):
        return {}
    files = {}
    for name in sorted(os.listdir(directory)):
        path = os.path.join(directory, name)
        if name.endswith(".tf") and os.path.isfile(path):
            with open(path, encoding="utf-8") as handle:
                files[name] = handle.read()
    return files


def git_reader(ref):
    def read(directory):
        listing = _git("ls-tree", "--name-only", ref, "--", f"{directory}/").splitlines()
        return {path: _git("show", f"{ref}:{path}") for path in listing if path.endswith(".tf")}

    return read


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", choices=("merge", "promote"))
    parser.add_argument("--all", action="store_true", help="todas las raíces con recursos")
    parser.add_argument("--include-onprem-sim", action="store_true")
    parser.add_argument("--base")
    parser.add_argument("--head")
    parser.add_argument("--stage")
    parser.add_argument("--env")
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    if args.all:
        targets, skipped = every_root(read_worktree, args.include_onprem_sim)
        environment = ""
    elif args.apply == "promote":
        try:
            targets, skipped = promote(args.stage, args.env, read_worktree)
        except ValueError as error:
            parser.error(str(error))
        environment = args.env
    else:
        if not args.base or not args.head:
            parser.error("se requieren --base y --head")
        merge_base = _git("merge-base", args.base, args.head).strip()
        # --no-renames: un archivo movido cuenta en el origen y en el destino.
        changed = _git("diff", "--name-only", "--no-renames", "-z", merge_base, args.head).split("\0")
        targets, skipped = detect([p for p in changed if p], read_worktree, git_reader(merge_base))
        if args.apply == "merge":
            targets = for_merge(targets)
            skipped = [s for s in skipped if not s["target"].endswith(("/qa", "/prod"))]
        environment = "dev"

    result = {"targets": targets, "skipped": skipped}
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(result, handle, ensure_ascii=False, indent=2)
    print(json.dumps(result, ensure_ascii=False, indent=2))

    outputs = {"targets": json.dumps(targets), "count": len(targets)}
    if args.apply:
        outputs["selected"] = json.dumps([t["target"] for t in targets])
        outputs["environment"] = environment
        outputs["required_environments"] = " ".join(required_environments(targets, environment))
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.writelines(f"{key}={value}\n" for key, value in outputs.items())


if __name__ == "__main__":
    main()

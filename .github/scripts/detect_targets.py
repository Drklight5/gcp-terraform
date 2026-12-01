"""Calcula qué etapas y entornos planificar en un PR.

Uso: python detect_targets.py --base <sha> --head <sha> --out detect.json

Se ejecuta en la raíz del repositorio, con el árbol de trabajo en el código a
planificar. Escribe `targets` y `count` en GITHUB_OUTPUT.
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
    "4-projects": ("SA_TF_PROJECTS", True),
    "5-workloads": ("SA_TF_WORKLOAD", True),
}
ENVIRONMENTS = ("dev", "qa", "prod")

_COMMENTS = re.compile(r"/\*.*?\*/|^[ \t]*(?:#|//)[^\n]*", re.S | re.M)
_RESOURCES = re.compile(r"^[ \t]*(?:resource|module)[ \t]+\"", re.M)
_LOCAL_SOURCE = re.compile(r"^[ \t]*source[ \t]*=[ \t]*\"(\.\.?/[^\"]*)\"", re.M)


def is_relevant(parts):
    """Descarta archivos que no cambian el plan."""
    name = parts[-1]
    if name == ".gitkeep" or name.endswith((".md", ".example", ".tftest.hcl")):
        return False
    return not {"tests", "examples"} & set(parts[:-1])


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
            else:
                # Archivo común de la etapa: afecta a todos sus entornos.
                roots.update((name, env) for env in ENVIRONMENTS)
    return roots, modules


def root_dir(stage, env):
    return f"stages/{stage}/envs/{env}" if env else f"stages/{stage}"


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
        for stage, (_, has_envs) in STAGES.items():
            for env in ENVIRONMENTS if has_envs else (None,):
                directory = root_dir(stage, env)
                used = module_closure(directory, read_head) | module_closure(directory, read_base)
                if used & modules:
                    roots.add((stage, env))

    targets, skipped = [], []
    for stage, env in sorted(roots, key=lambda r: (r[0], ENVIRONMENTS.index(r[1]) if r[1] else 0)):
        directory = root_dir(stage, env)
        name = f"{stage}/{env}" if env else stage
        head, base = read_head(directory), read_base(directory)
        if not has_resources(head) and not has_resources(base):
            skipped.append({"target": name, "reason": "todavía no tiene recursos"})
        elif not head:
            skipped.append({"target": name, "reason": "se eliminaron sus archivos .tf: revisar a mano qué se destruiría"})
        else:
            # Si perdió todos sus recursos se planifica: el plan muestra los borrados.
            targets.append({
                "target": name,
                "slug": name.replace("/", "-"),
                "dir": directory,
                "prefix": name,
                "environment": env or "",
                "sa_var": STAGES[stage][0],
            })
    return targets, skipped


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
    parser.add_argument("--base", required=True)
    parser.add_argument("--head", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    merge_base = _git("merge-base", args.base, args.head).strip()
    # --no-renames: un archivo movido cuenta en el origen y en el destino.
    changed = _git("diff", "--name-only", "--no-renames", "-z", merge_base, args.head).split("\0")
    targets, skipped = detect([p for p in changed if p], read_worktree, git_reader(merge_base))

    result = {"targets": targets, "skipped": skipped}
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(result, handle, ensure_ascii=False, indent=2)
    print(json.dumps(result, ensure_ascii=False, indent=2))

    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.write(f"targets={json.dumps(targets)}\n")
            handle.write(f"count={len(targets)}\n")


if __name__ == "__main__":
    main()

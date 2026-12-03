"""Clasifica el resultado de `terraform plan -detailed-exitcode` de cada raíz.

  python drift.py fragment --target <raíz> --work <dir> --exit-code <n> --out <archivo.json>
  python drift.py report --detect detect.json --fragments <dir> --summary resumen.md \
      --issue issue.md [--run-url <url>]

`fragment` corre en cada job de plan y es lo único que sale de él: direcciones de
recursos y acciones, nunca valores de atributos (igual que report.py). `report` une los
fragmentos y escribe `drift`, `errors` y `status_line` en GITHUB_OUTPUT.

Estados de una raíz:
  sin-cambios  código de salida 0.
  apagada      etapas 3 y 5 (pasan casi todo el tiempo apagadas): el plan solo propone
               crear todo y el estado no tiene recursos. No es deriva.
  drift        código de salida 2 en cualquier otro caso: hay cambios sin aplicar o
               recursos modificados fuera de Terraform.
  error        el plan falló (código 1) o la raíz no llegó a planificarse.
"""

import argparse
import json
import os
from collections import Counter

from mask import mask
from report import ORDER, _code, _errors, _load, _masked, plan_summary

# Etapas que pasan casi todo el tiempo apagadas (costo): un plan que solo crea es "apagada".
OFTEN_OFF = ("3-networks/", "5-workloads/")
OK, OFF, DRIFT, ERROR = "sin-cambios", "apagada", "drift", "error"
TITLE = "Drift detectado"
ICONS = {OK: "✅", OFF: "💤", DRIFT: "⚠️", ERROR: "❌"}
LABELS = {
    OK: "sin cambios",
    OFF: "apagada",
    DRIFT: "drift",
    ERROR: "error",
}


def _managed(module):
    """Recursos gestionados (no datos) de un módulo del estado previo, con sus hijos."""
    found = [r for r in module.get("resources", []) if r.get("mode") == "managed"]
    for child in module.get("child_modules", []):
        found += _managed(child)
    return found


def state_has_resources(plan):
    root = ((plan.get("prior_state") or {}).get("values") or {}).get("root_module") or {}
    return bool(_managed(root))


def only_creates(plan):
    """El plan solo propone crear (ninguna modificación, reemplazo ni borrado)."""
    actions = [tuple(c["change"]["actions"]) for c in plan.get("resource_changes", [])]
    pending = [a for a in actions if a not in (("no-op",), ("read",))]
    return bool(pending) and all(a == ("create",) for a in pending)


def classify(target, exit_code, plan):
    if exit_code == 0:
        return OK
    if exit_code != 2 or plan is None:
        return ERROR
    if target.startswith(OFTEN_OFF) and only_creates(plan) and not state_has_resources(plan):
        return OFF
    return DRIFT


def build_fragment(target, work, exit_code):
    plan = _load(work, "plan.json")
    state = classify(target, exit_code, plan)
    fragment = {"target": target, "state": state}
    if state == ERROR:
        fragment["errors"] = _errors(work)
    elif state in (DRIFT, OFF):
        summary = plan_summary(plan, "success", work)
        fragment.update(counts=summary["counts"], changes=summary["changes"], total=summary["total"])
    return _masked(fragment)


def _counts(fragment):
    parts = [f"{fragment['counts'][a]} {a}" for a in ORDER if fragment.get("counts", {}).get(a)]
    return ", ".join(parts) or "—"


def _lines(title, items, total):
    lines = [f"**{title}**", ""] + [f"- {item}" for item in items]
    if total > len(items):
        lines.append(f"- … y {total - len(items)} más (ver el log del job)")
    return lines + [""]


def render(targets, fragments, run_url=""):
    """Devuelve (resumen, cuerpo del issue, estados) a partir de los fragmentos."""
    by_name = {f["target"]: f for f in fragments}
    rows, details, states = [], [], {}
    for name in targets:
        # Sin fragmento: el job murió antes de planificar (autenticación, init...).
        fragment = by_name.get(name) or {"target": name, "state": ERROR, "errors": []}
        state = fragment["state"]
        states[name] = state
        rows.append(f"| `{name}` | {ICONS[state]} {LABELS[state]} | {_counts(fragment) if state == DRIFT else '—'} |")
        if state == DRIFT:
            body = [f"<details open><summary><b>{name}</b></summary>", ""]
            changes = [f"{action}: {_code(address)}" for action, address in fragment["changes"]]
            body += _lines("Cambios que propone el plan", changes, fragment["total"])
            details.append("\n".join(body + ["</details>", ""]))
        elif state == ERROR:
            errors = [_code(e) for e in fragment.get("errors", [])] or ["el plan no llegó a ejecutarse (ver el log del job)"]
            body = [f"<details open><summary><b>{name}</b></summary>", ""]
            details.append("\n".join(body + _lines("Error", errors, len(errors)) + ["</details>", ""]))

    counts = Counter(states.values())
    head = [
        "| Raíz | Estado | Cambios |",
        "|---|---|---|",
        *rows,
        "",
    ]
    off = [n for n, s in states.items() if s == OFF]
    notes = []
    if off:
        notes.append(f"💤 Apagadas (el plan solo propone crear todo; no es deriva): {', '.join(f'`{n}`' for n in off)}.")
    if run_url:
        notes.append(f"[Ver la ejecución]({run_url})")
    summary = "\n".join(["## Detección de deriva", "", *head, *notes, "", *details]).rstrip() + "\n"
    issue = "\n".join([
        "El plan diario detectó cambios sin aplicar o recursos modificados fuera de Terraform.",
        "",
        *head,
        *notes,
        "",
        *details,
        "Qué hacer: revisar si el cambio es legítimo (entonces va a código y se aplica por PR) o es deriva "
        "(entonces se corrige en GCP o se vuelve a aplicar la raíz).",
    ]).rstrip() + "\n"
    return mask(summary), mask(issue), counts


def _fragments(directory):
    found = []
    for name in sorted(os.listdir(directory)) if os.path.isdir(directory) else []:
        if name.endswith(".json"):
            with open(os.path.join(directory, name), encoding="utf-8") as handle:
                found.append(json.load(handle))
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    frag = sub.add_parser("fragment")
    frag.add_argument("--target", required=True)
    frag.add_argument("--work", required=True)
    frag.add_argument("--exit-code", type=int, required=True)
    frag.add_argument("--out", required=True)

    rep = sub.add_parser("report")
    rep.add_argument("--detect", required=True)
    rep.add_argument("--fragments", required=True)
    rep.add_argument("--summary", required=True)
    rep.add_argument("--issue", required=True)
    rep.add_argument("--run-url", default="")

    args = parser.parse_args()
    if args.command == "fragment":
        with open(args.out, "w", encoding="utf-8") as handle:
            json.dump(build_fragment(args.target, args.work, args.exit_code), handle, ensure_ascii=False)
        return

    with open(args.detect, encoding="utf-8") as handle:
        targets = [t["target"] for t in json.load(handle)["targets"]]
    summary, issue, counts = render(targets, _fragments(args.fragments), args.run_url)
    with open(args.summary, "w", encoding="utf-8") as handle:
        handle.write(summary)
    with open(args.issue, "w", encoding="utf-8") as handle:
        handle.write(issue)
    print(summary)

    outputs = {
        "drift": counts[DRIFT],
        "errors": counts[ERROR],
        "status_line": ", ".join(f"{counts[s]} {LABELS[s]}" for s in (OK, OFF, DRIFT, ERROR) if counts[s]),
    }
    output = os.environ.get("GITHUB_OUTPUT")
    if output:
        with open(output, "a", encoding="utf-8") as handle:
            handle.writelines(f"{key}={value}\n" for key, value in outputs.items())


if __name__ == "__main__":
    main()

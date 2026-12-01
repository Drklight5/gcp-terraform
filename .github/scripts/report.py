"""Resumen público del plan, de OPA y del costo.

  python report.py fragment --target <nombre> --work <dir> --out <archivo.json>
  python report.py comment --detect detect.json --fragments <dir> --out comment.md

`fragment` corre en cada job de plan y es lo único que sale de él: direcciones
de recursos y acciones, nunca valores de atributos. `comment` une los
fragmentos. Todo el texto se enmascara con mask.py.
"""

import argparse
import json
import os
from collections import Counter
from decimal import Decimal, InvalidOperation

from mask import mask

MARKER = "<!-- pr-plan -->"
COMMENT_LIMIT = 65536
ITEM_LIMIT = 50

ACTIONS = {
    ("create",): "crear",
    ("update",): "modificar",
    ("delete",): "destruir",
    ("delete", "create"): "reemplazar",
    ("create", "delete"): "reemplazar",
    ("forget",): "olvidar",
    ("create", "forget"): "reemplazar",
}
ORDER = ("crear", "modificar", "reemplazar", "destruir", "olvidar", "importar")


def _load(work, name):
    try:
        with open(os.path.join(work, name), encoding="utf-8") as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return None


def _errors(work):
    """Solo los títulos de los diagnósticos; el detalle queda en el log del job."""
    found = []
    for name in ("init.log", "plan.log"):
        try:
            with open(os.path.join(work, name), encoding="utf-8", errors="replace") as handle:
                found += [line.strip() for line in handle if line.startswith("Error:")]
        except OSError:
            pass
    return list(dict.fromkeys(found))[:ITEM_LIMIT]


def plan_summary(plan, outcome, work):
    if outcome != "success" or plan is None:
        ran = outcome in ("success", "failure")
        return {"status": "failed" if ran else "not_run", "errors": _errors(work)}
    counts, changes = Counter(), []
    for resource in plan.get("resource_changes", []):
        change = resource["change"]
        action = ACTIONS.get(tuple(change["actions"]))
        if change.get("importing"):
            counts["importar"] += 1
            action = f"importar y {action}" if action else "importar"
        base = ACTIONS.get(tuple(change["actions"]))
        if base:
            counts[base] += 1
        if action:
            changes.append([action, resource["address"]])
    return {"status": "ok", "counts": counts, "changes": changes[:ITEM_LIMIT], "total": len(changes)}


def opa_summary(results, outcome):
    if outcome not in ("success", "failure"):
        return {"status": "not_run", "failures": [], "warnings": []}
    failures, warnings = [], []
    for entry in results or []:
        failures += [item["msg"] for item in entry.get("failures") or []]
        warnings += [item["msg"] for item in entry.get("warnings") or []]
    if failures:
        status = "failed"
    elif outcome == "success" and results:
        status = "passed"
    else:
        status = "error"
    return {
        "status": status,
        "failures": sorted(failures)[:ITEM_LIMIT],
        "total_failures": len(failures),
        "warnings": sorted(warnings)[:ITEM_LIMIT],
        "total_warnings": len(warnings),
    }


def _amount(value):
    try:
        return f"{Decimal(str(value)):,.2f}"
    except (InvalidOperation, ValueError):
        return None


def cost_summary(cost, outcome):
    if outcome != "success" or cost is None:
        return {"status": "unavailable"}
    return {
        "status": "ok",
        "currency": cost.get("currency") or "USD",
        "monthly": _amount(cost.get("totalMonthlyCost")),
        "diff": _amount(cost.get("diffTotalMonthlyCost")),
        "unsupported": (cost.get("summary") or {}).get("totalUnsupportedResources") or 0,
    }


def _masked(value):
    if isinstance(value, str):
        return mask(value)
    if isinstance(value, dict):
        return {key: _masked(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_masked(item) for item in value]
    return value


def build_fragment(target, work, outcomes):
    return _masked({
        "target": target,
        "plan": plan_summary(_load(work, "plan.json"), outcomes.get("plan"), work),
        "opa": opa_summary(_load(work, "conftest.json"), outcomes.get("conftest")),
        "cost": cost_summary(_load(work, "cost.json"), outcomes.get("infracost")),
    })


def _code(text):
    """Texto no confiable dentro de un span de código (sin formato ni menciones)."""
    return "`" + " ".join(str(text).replace("`", "'").split()) + "`"


def _counts(plan):
    if plan["status"] != "ok":
        return "❌ falló" if plan["status"] == "failed" else "⚠️ no ejecutado"
    parts = [f"{plan['counts'][a]} {a}" for a in ORDER if plan["counts"].get(a)]
    return ", ".join(parts) or "sin cambios"


def _opa(opa):
    if opa["status"] == "passed":
        warnings = opa.get("total_warnings")
        return f"✅ pasa ({warnings} avisos)" if warnings else "✅ pasa"
    if opa["status"] == "failed":
        return f"❌ {opa['total_failures']} violaciones"
    return "❌ error al evaluar" if opa["status"] == "error" else "⚠️ no ejecutado"


def _cost(cost):
    if cost["status"] != "ok" or cost.get("monthly") is None:
        return "no disponible", "—"
    unit = cost["currency"]
    diff = f"{cost['diff']} {unit}" if cost.get("diff") is not None else "—"
    return f"{cost['monthly']} {unit}", diff


def _items(title, items, total):
    lines = [f"**{title}**", ""] + [f"- {item}" for item in items]
    if total > len(items):
        lines.append(f"- … y {total - len(items)} más (ver el log del job)")
    return lines + [""]


def _details(fragment):
    plan, opa, cost = fragment["plan"], fragment["opa"], fragment["cost"]
    failed = plan["status"] != "ok" or opa["status"] != "passed"
    lines = [
        f"<details{' open' if failed else ''}><summary><b>{fragment['target']}</b></summary>",
        "",
    ]
    if plan.get("errors"):
        lines += _items("Errores de Terraform", [_code(e) for e in plan["errors"]], len(plan["errors"]))
    if plan.get("changes"):
        changes = [f"{action}: {_code(address)}" for action, address in plan["changes"]]
        lines += _items("Cambios del plan", changes, plan["total"])
    if opa.get("failures"):
        lines += _items("Violaciones de OPA", [_code(m) for m in opa["failures"]], opa["total_failures"])
    if opa.get("warnings"):
        lines += _items("Avisos de OPA", [_code(m) for m in opa["warnings"]], opa["total_warnings"])
    if cost.get("unsupported"):
        lines += [f"Infracost no estima {cost['unsupported']} recursos.", ""]
    return "\n".join(lines + ["</details>", ""])


def _not_run(target):
    return {
        "target": target,
        "plan": {"status": "not_run"},
        "opa": {"status": "not_run"},
        "cost": {"status": "unavailable"},
    }


def render_comment(detect, fragments, run_url=""):
    by_target = {fragment["target"]: fragment for fragment in fragments}
    results = [by_target.get(t["target"]) or _not_run(t["target"]) for t in detect["targets"]]

    head = [MARKER, "## Terraform plan", ""]
    if results:
        head += ["| Etapa / entorno | Plan | OPA | Costo mensual | Diferencia |", "|---|---|---|---|---|"]
        for result in results:
            monthly, diff = _cost(result["cost"])
            head.append(
                f"| {result['target']} | {_counts(result['plan'])} | {_opa(result['opa'])} | {monthly} | {diff} |"
            )
    else:
        head.append("No hay etapas ni entornos modificados con recursos que planificar.")
    head.append("")
    if detect["skipped"]:
        head += ["**Omitidos**", ""]
        head += [f"- {item['target']}: {item['reason']}" for item in detect["skipped"]]
        head.append("")

    foot = ["`stages/0-bootstrap` no se planifica aquí: se aplica a mano."]
    if run_url:
        foot.append(f"[Ver la ejecución]({run_url})")
    foot = "\n".join(foot) + "\n"

    body = "\n".join(head) + "\n"
    omitted = "_Detalle omitido por tamaño: ver el log de los jobs._\n\n"
    budget = COMMENT_LIMIT - len(foot) - len(omitted)
    truncated = False
    for result in results:
        section = mask(_details(result))
        if len(body) + len(section) + 1 > budget:
            truncated = True
            continue
        body += section + "\n"
    if truncated:
        body += omitted
    return mask(body + foot)[:COMMENT_LIMIT]


def _read_fragments(directory):
    fragments = []
    for folder, _, names in os.walk(directory):
        for name in sorted(names):
            if name == "fragment.json":
                data = _load(folder, name)
                if data:
                    fragments.append(data)
    return fragments


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    fragment = commands.add_parser("fragment")
    fragment.add_argument("--target", required=True)
    fragment.add_argument("--work", required=True)
    fragment.add_argument("--out", required=True)
    comment = commands.add_parser("comment")
    comment.add_argument("--detect", required=True)
    comment.add_argument("--fragments", required=True)
    comment.add_argument("--out", required=True)
    comment.add_argument("--run-url", default="")
    args = parser.parse_args()

    if args.command == "fragment":
        # Resultado (`outcome`) de cada paso del job.
        outcomes = {name: os.environ.get(f"{name.upper()}_OUTCOME") for name in ("plan", "conftest", "infracost")}
        text = json.dumps(build_fragment(args.target, args.work, outcomes), ensure_ascii=False)
    else:
        with open(args.detect, encoding="utf-8") as handle:
            detect = json.load(handle)
        text = render_comment(detect, _read_fragments(args.fragments), args.run_url)
    with open(args.out, "w", encoding="utf-8") as handle:
        handle.write(text)


if __name__ == "__main__":
    main()

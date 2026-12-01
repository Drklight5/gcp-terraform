import json
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import report  # noqa: E402

# Valores ficticios.
ORG, BILLING = "123456789012", "0A1B2C-3D4E5F-6A7B8C"
ENV = {"MASK_ORG_ID": ORG, "MASK_BILLING_ACCOUNT": BILLING}
SUCCESS = {"plan": "success", "conftest": "success", "infracost": "success"}


def change(address, actions, **extra):
    return {"address": address, "change": {"actions": actions, **extra}}


PLAN = {
    "variables": {"org_id": {"value": ORG}, "billing_account": {"value": BILLING}},
    "resource_changes": [
        change(f'google_organization_iam_member.tf["{ORG}"]', ["create"], after={"org_id": ORG}),
        change("google_project.a", ["delete", "create"], after={"billing_account": BILLING}),
        change("google_project.b", ["no-op"]),
        change("google_project.c", ["no-op"], importing={"id": "c"}),
        change("data.google_project.d", ["read"]),
    ],
}


@mock.patch.dict(os.environ, ENV)
class ReportTest(unittest.TestCase):
    def fragment(self, files, outcomes):
        with tempfile.TemporaryDirectory() as work:
            for name, content in files.items():
                with open(os.path.join(work, name), "w", encoding="utf-8") as handle:
                    handle.write(content if isinstance(content, str) else json.dumps(content))
            return report.build_fragment("1-org", work, outcomes)

    def comment(self, fragments, targets=("1-org",), skipped=()):
        detect = {"targets": [{"target": t} for t in targets], "skipped": list(skipped)}
        return report.render_comment(detect, fragments, "https://example.com/run")

    def assert_clean(self, text):
        self.assertNotIn(ORG, text)
        self.assertNotIn(BILLING, text)

    def test_plan_correcto(self):
        cost = {"currency": "USD", "totalMonthlyCost": "1234.5", "diffTotalMonthlyCost": "10"}
        conftest = [{"successes": 3}]
        fragment = self.fragment(
            {"plan.json": PLAN, "conftest.json": conftest, "cost.json": cost}, SUCCESS
        )
        self.assertEqual(fragment["plan"]["counts"], {"crear": 1, "reemplazar": 1, "importar": 1})
        self.assertEqual(fragment["opa"]["status"], "passed")
        self.assert_clean(json.dumps(fragment))
        body = self.comment([fragment])
        self.assertIn("| 1-org | 1 crear, 1 reemplazar, 1 importar | ✅ pasa | 1,234.50 USD | 10.00 USD |", body)
        self.assertIn("[ORG_ID]", body)
        self.assertNotIn("google_project.b", body)
        self.assert_clean(body)
        self.assertTrue(body.startswith(report.MARKER))

    def test_opa_falla_e_infracost_no_disponible(self):
        conftest = [{"failures": [{"msg": f"[labels] x: cuenta {BILLING} @alguien"}]}]
        outcomes = {"plan": "success", "conftest": "failure", "infracost": "failure"}
        fragment = self.fragment({"plan.json": PLAN, "conftest.json": conftest}, outcomes)
        self.assertEqual(fragment["opa"]["status"], "failed")
        body = self.comment([fragment])
        self.assertIn("❌ 1 violaciones", body)
        self.assertIn("no disponible", body)
        self.assertIn("`[labels] x: cuenta [BILLING_ACCOUNT] @alguien`", body)
        self.assert_clean(body)

    def test_conftest_sin_salida_es_error(self):
        outcomes = {"plan": "success", "conftest": "failure"}
        fragment = self.fragment({"plan.json": PLAN, "conftest.json": "no es json"}, outcomes)
        self.assertEqual(fragment["opa"]["status"], "error")

    def test_plan_fallido_muestra_solo_titulos_enmascarados(self):
        log = f"Error: sin permiso en organizations/{ORG}\n\n  detalle con valor privado\n"
        fragment = self.fragment({"plan.log": log}, {"plan": "failure", "conftest": "skipped"})
        self.assertEqual(fragment["plan"]["status"], "failed")
        self.assertEqual(fragment["opa"]["status"], "not_run")
        body = self.comment([fragment])
        self.assertIn("organizations/[ORG_ID]", body)
        self.assertNotIn("detalle con valor privado", body)
        self.assert_clean(body)

    def test_objetivo_sin_fragmento(self):
        body = self.comment([], targets=("3-networks/dev",))
        self.assertIn("| 3-networks/dev | ⚠️ no ejecutado | ⚠️ no ejecutado |", body)

    def test_sin_objetivos_lista_omitidos(self):
        body = self.comment([], targets=(), skipped=[{"target": "1-org", "reason": "todavía no tiene recursos"}])
        self.assertIn("No hay etapas ni entornos", body)
        self.assertIn("- 1-org: todavía no tiene recursos", body)

    def test_respeta_el_limite_de_github(self):
        fragments = [
            {
                "target": f"t{i}",
                "plan": {"status": "ok", "counts": {"crear": 50}, "total": 80,
                         "changes": [["crear", "x" * 300]] * 50},
                "opa": {"status": "passed"},
                "cost": {"status": "unavailable"},
            }
            for i in range(9)
        ]
        body = self.comment(fragments, targets=[f"t{i}" for i in range(9)])
        self.assertLessEqual(len(body), report.COMMENT_LIMIT)
        self.assertIn("Detalle omitido", body)
        self.assertEqual(body.count("<details"), body.count("</details>"))
        self.assertIn("| t8 |", body)


if __name__ == "__main__":
    unittest.main()

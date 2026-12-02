import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from detect_targets import detect, for_merge, promote, required_environments  # noqa: E402

RESOURCE = {"main.tf": 'resource "google_compute_network" "vpc" {\n}\n'}
EMPTY = {"versions.tf": 'terraform {\n  required_version = "~> 1.16.0"\n}\n'}


def run(changed, head=None, base=None):
    head, base = head or {}, base or {}
    targets, skipped = detect(changed, lambda d: head.get(d, {}), lambda d: base.get(d, {}))
    return [t["target"] for t in targets], [s["target"] for s in skipped]


class DetectTest(unittest.TestCase):
    def test_bootstrap_se_excluye(self):
        head = {"stages/0-bootstrap": RESOURCE}
        self.assertEqual(run(["stages/0-bootstrap/main.tf"], head), ([], []))

    def test_etapa_sin_entornos(self):
        head = {"stages/1-org": RESOURCE}
        targets, _ = detect(["stages/1-org/main.tf"], lambda d: head.get(d, {}), lambda d: {})
        self.assertEqual(
            targets,
            [{
                "target": "1-org",
                "slug": "1-org",
                "dir": "stages/1-org",
                "prefix": "1-org",
                "environment": "",
                "sa_var": "SA_TF_ORG",
            }],
        )

    def test_solo_el_entorno_modificado(self):
        head = {f"stages/3-networks/envs/{e}": RESOURCE for e in ("dev", "qa", "prod")}
        self.assertEqual(run(["stages/3-networks/envs/qa/main.tf"], head), (["3-networks/qa"], []))

    def test_hub_y_onprem_sim_son_raices_propias(self):
        head = {f"stages/3-networks/{u}": RESOURCE for u in ("hub", "onprem-sim", "envs/dev")}
        self.assertEqual(run(["stages/3-networks/hub/main.tf"], head), (["3-networks/hub"], []))
        targets, _ = detect(
            ["stages/3-networks/onprem-sim/main.tf"], lambda d: head.get(d, {}), lambda d: {}
        )
        self.assertEqual(targets[0]["dir"], "stages/3-networks/onprem-sim")
        self.assertEqual(targets[0]["prefix"], "3-networks/onprem-sim")
        self.assertEqual(targets[0]["environment"], "")

    def test_orden_de_networks(self):
        head = {f"stages/3-networks/{u}": RESOURCE for u in ("hub", "onprem-sim", "envs/dev")}
        targets, skipped = run(["stages/3-networks/versions.tf"], head)
        self.assertEqual(targets, ["3-networks/hub", "3-networks/onprem-sim", "3-networks/dev"])
        self.assertEqual(skipped, ["3-networks/qa", "3-networks/prod"])

    def test_projects_es_raiz_unica_con_entorno_org(self):
        head = {"stages/4-projects": RESOURCE}
        targets, _ = detect(["stages/4-projects/main.tf"], lambda d: head.get(d, {}), lambda d: {})
        self.assertEqual(
            targets,
            [{
                "target": "4-projects",
                "slug": "4-projects",
                "dir": "stages/4-projects",
                "prefix": "4-projects",
                "environment": "",
                "sa_var": "SA_TF_PROJECTS",
            }],
        )
        self.assertEqual(required_environments(targets, "dev"), ["org"])

    def test_hub_solo_es_raiz_propia_en_networks(self):
        head = {f"stages/5-workloads/envs/{e}": RESOURCE for e in ("dev", "qa", "prod")}
        targets, _ = run(["stages/5-workloads/hub/main.tf"], head)
        self.assertEqual(targets, ["5-workloads/dev", "5-workloads/qa", "5-workloads/prod"])

    def test_archivo_comun_afecta_los_entornos_y_omite_los_vacios(self):
        head = {"stages/5-workloads/envs/dev": RESOURCE, "stages/5-workloads/envs/qa": EMPTY}
        self.assertEqual(
            run(["stages/5-workloads/versions.tf"], head),
            (["5-workloads/dev"], ["5-workloads/qa", "5-workloads/prod"]),
        )

    def test_cuenta_de_servicio_de_workloads(self):
        head = {"stages/5-workloads/envs/dev": RESOURCE}
        targets, _ = detect(
            ["stages/5-workloads/envs/dev/main.tf"], lambda d: head.get(d, {}), lambda d: {}
        )
        self.assertEqual(targets[0]["sa_var"], "SA_TF_WORKLOAD")

    def test_etapa_sin_recursos_se_omite(self):
        head = {"stages/2-security": EMPTY}
        self.assertEqual(run(["stages/2-security/versions.tf"], head), ([], ["2-security"]))

    def test_recursos_comentados_no_cuentan(self):
        code = '# resource "a" "b" {}\n/*\nmodule "c" {}\n*/\n// resource "d" "e" {}\n'
        head = {"stages/1-org": {"main.tf": code}}
        self.assertEqual(run(["stages/1-org/main.tf"], head), ([], ["1-org"]))

    def test_documentacion_y_pruebas_no_disparan(self):
        changed = [
            "stages/1-org/README.md",
            "stages/1-org/terraform.tfvars.example",
            "stages/1-org/tests/org.tftest.hcl",
            "stages/3-networks/envs/dev/.gitkeep",
            "modules/kms/tests/kms.tftest.hcl",
            "modules/kms/examples/basic/main.tf",
            "policies/labels.rego",
        ]
        head = {"stages/1-org": RESOURCE}
        self.assertEqual(run(changed, head), ([], []))

    def test_borrar_todos_los_recursos_si_se_planifica(self):
        head, base = {"stages/1-org": EMPTY}, {"stages/1-org": RESOURCE}
        self.assertEqual(run(["stages/1-org/main.tf"], head, base), (["1-org"], []))

    def test_directorio_eliminado_se_reporta(self):
        base = {"stages/1-org": RESOURCE}
        targets, skipped = detect(["stages/1-org/main.tf"], lambda d: {}, lambda d: base.get(d, {}))
        self.assertEqual(targets, [])
        self.assertIn("revisar a mano", skipped[0]["reason"])

    def test_cambio_en_modulo_indirecto(self):
        head = {
            "stages/5-workloads/envs/prod": {"main.tf": 'module "a" {\n  source = "../../../../modules/a"\n}\n'},
            "modules/a": {"main.tf": 'module "b" {\n  source = "../b"\n}\n'},
            "modules/b": RESOURCE,
            "stages/1-org": RESOURCE,
        }
        self.assertEqual(run(["modules/b/main.tf"], head), (["5-workloads/prod"], []))

    def test_modulo_sin_uso_no_dispara(self):
        head = {"stages/1-org": RESOURCE}
        self.assertEqual(run(["modules/kms/main.tf"], head), ([], []))


class ApplyTest(unittest.TestCase):
    HEAD = {
        "stages/1-org": RESOURCE,
        "stages/3-networks/hub": RESOURCE,
        "stages/3-networks/onprem-sim": RESOURCE,
        **{f"stages/3-networks/envs/{e}": RESOURCE for e in ("dev", "qa", "prod")},
        "stages/5-workloads/envs/qa": RESOURCE,
    }

    def read(self, directory):
        return self.HEAD.get(directory, {})

    def test_merge_no_aplica_qa_ni_prod(self):
        changed = [
            "stages/1-org/main.tf",
            "stages/3-networks/versions.tf",
            "stages/5-workloads/envs/qa/main.tf",
        ]
        targets, _ = detect(changed, self.read, lambda d: {})
        self.assertEqual(
            [t["target"] for t in for_merge(targets)],
            ["1-org", "3-networks/hub", "3-networks/onprem-sim", "3-networks/dev"],
        )

    def test_promocion_de_networks_incluye_hub_sin_onprem_sim(self):
        targets, skipped = promote("3-networks", "prod", self.read)
        self.assertEqual([t["target"] for t in targets], ["3-networks/hub", "3-networks/prod"])
        self.assertEqual(skipped, [])

    def test_promocion_de_otra_etapa(self):
        targets, _ = promote("5-workloads", "qa", self.read)
        self.assertEqual([t["target"] for t in targets], ["5-workloads/qa"])
        targets, skipped = promote("5-workloads", "prod", self.read)
        self.assertEqual(targets, [])
        self.assertEqual(skipped[0]["target"], "5-workloads/prod")

    def test_promocion_invalida(self):
        for stage, env in (("1-org", "qa"), ("0-bootstrap", "qa"), ("4-projects", "qa"), ("3-networks", "dev"), (None, None)):
            with self.assertRaises(ValueError):
                promote(stage, env, self.read)

    def test_entornos_que_exigen_revisores(self):
        org = [{"target": "2-security"}]
        networks = [{"target": "3-networks/dev"}]
        self.assertEqual(required_environments(org, "dev"), ["org"])
        self.assertEqual(required_environments(networks, "dev"), [])
        self.assertEqual(required_environments(networks, "qa"), [])
        self.assertEqual(required_environments(networks, "prod"), ["prod"])
        self.assertEqual(required_environments([], "prod"), [])


if __name__ == "__main__":
    unittest.main()

import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import detect_targets  # noqa: E402
import drift  # noqa: E402
import orphans  # noqa: E402


def change(address, actions):
    return {"address": address, "change": {"actions": actions}}


def plan(changes, state_resources=()):
    managed = [{"address": a, "mode": "managed"} for a in state_resources]
    return {
        "resource_changes": [change(a, act) for a, act in changes],
        "prior_state": {"values": {"root_module": {"resources": managed}}},
    }


class Classify(unittest.TestCase):
    def test_sin_cambios(self):
        self.assertEqual(drift.classify("1-org", 0, plan([])), drift.OK)

    def test_error_del_plan(self):
        self.assertEqual(drift.classify("1-org", 1, None), drift.ERROR)
        self.assertEqual(drift.classify("1-org", 2, None), drift.ERROR)

    def test_etapa_apagada_solo_crea(self):
        p = plan([("google_a.x", ["create"]), ("google_b.y", ["create"])])
        for target in ("5-workloads/dev", "3-networks/hub", "3-networks/prod"):
            self.assertEqual(drift.classify(target, 2, p), drift.OFF)

    def test_solo_crear_en_otra_etapa_es_drift(self):
        p = plan([("google_a.x", ["create"])])
        self.assertEqual(drift.classify("1-org", 2, p), drift.DRIFT)
        self.assertEqual(drift.classify("4-projects", 2, p), drift.DRIFT)

    def test_etapa_levantada_con_cambios_es_drift(self):
        modifica = plan([("google_a.x", ["update"])], state_resources=["google_a.x"])
        self.assertEqual(drift.classify("5-workloads/prod", 2, modifica), drift.DRIFT)
        # Parte levantada, parte por crear: no está apagada.
        parcial = plan([("google_b.y", ["create"])], state_resources=["google_a.x"])
        self.assertEqual(drift.classify("5-workloads/prod", 2, parcial), drift.DRIFT)

    def test_reemplazo_o_borrado_no_es_apagada(self):
        p = plan([("google_a.x", ["delete", "create"])])
        self.assertEqual(drift.classify("5-workloads/dev", 2, p), drift.DRIFT)

    def test_modulos_hijos_cuentan_como_estado(self):
        p = plan([("module.m.google_b.y", ["create"])])
        p["prior_state"] = {"values": {"root_module": {"child_modules": [{"resources": [{"mode": "managed"}]}]}}}
        self.assertEqual(drift.classify("5-workloads/dev", 2, p), drift.DRIFT)

    def test_los_datos_no_cuentan_como_estado(self):
        p = plan([("google_a.x", ["create"])])
        p["prior_state"] = {"values": {"root_module": {"resources": [{"mode": "data"}]}}}
        self.assertEqual(drift.classify("5-workloads/dev", 2, p), drift.OFF)


class Fragment(unittest.TestCase):
    def _fragment(self, target, code, body):
        with tempfile.TemporaryDirectory() as work:
            with open(os.path.join(work, "plan.json"), "w", encoding="utf-8") as handle:
                json.dump(body, handle)
            return drift.build_fragment(target, work, code)

    def test_drift_lista_direcciones_sin_valores(self):
        body = plan([("google_a.x", ["update"])], ["google_a.x"])
        body["resource_changes"][0]["change"]["after"] = {"secreto": "no debe salir"}
        fragment = self._fragment("1-org", 2, body)
        self.assertEqual(fragment["state"], drift.DRIFT)
        self.assertEqual(fragment["changes"], [["modificar", "google_a.x"]])
        self.assertNotIn("no debe salir", json.dumps(fragment))

    def test_error_lee_los_titulos(self):
        with tempfile.TemporaryDirectory() as work:
            with open(os.path.join(work, "plan.log"), "w", encoding="utf-8") as handle:
                handle.write("Error: Backend initialization required\ndetalle largo\n")
            fragment = drift.build_fragment("1-org", work, 1)
        self.assertEqual(fragment["state"], drift.ERROR)
        self.assertEqual(fragment["errors"], ["Error: Backend initialization required"])


class Render(unittest.TestCase):
    def test_resumen_e_issue(self):
        fragments = [
            {"target": "1-org", "state": drift.OK},
            {"target": "5-workloads/dev", "state": drift.OFF, "counts": {"crear": 9}, "changes": [["crear", "a.b"]], "total": 1},
            {"target": "2-security", "state": drift.DRIFT, "counts": {"modificar": 1}, "changes": [["modificar", "google_kms.k"]], "total": 1},
        ]
        targets = ["1-org", "2-security", "5-workloads/dev", "4-projects"]
        summary, issue, counts = drift.render(targets, fragments, "https://example.test/run/1")
        self.assertEqual(counts[drift.DRIFT], 1)
        self.assertEqual(counts[drift.OFF], 1)
        # Sin fragmento: la raíz no llegó a planificarse.
        self.assertEqual(counts[drift.ERROR], 1)
        self.assertIn("💤 apagada", summary)
        self.assertIn("modificar: `google_kms.k`", issue)
        self.assertIn("no es deriva", issue)
        self.assertNotIn("crear: `a.b`", issue)  # lo apagado no se detalla

    def test_apagada_no_cuenta_como_drift(self):
        _, _, counts = drift.render(["5-workloads/dev"], [
            {"target": "5-workloads/dev", "state": drift.OFF, "counts": {"crear": 3}, "changes": [], "total": 0}], "")
        self.assertEqual(counts[drift.DRIFT], 0)


class EveryRoot(unittest.TestCase):
    def test_todas_las_raices_con_recursos(self):
        with_resources = 'resource "x" "y" {}'
        files = lambda directory: {"main.tf": with_resources} if "4-projects" not in directory else {}  # noqa: E731
        targets, skipped = detect_targets.every_root(files)
        names = [t["target"] for t in targets]
        self.assertIn("1-org", names)
        self.assertIn("3-networks/hub", names)
        self.assertIn("5-workloads/prod", names)
        self.assertNotIn("3-networks/onprem-sim", names)
        self.assertNotIn("0-bootstrap", names)
        self.assertEqual([s["target"] for s in skipped], ["4-projects"])

    def test_onprem_sim_solo_si_esta_activo(self):
        files = lambda directory: {"main.tf": 'resource "x" "y" {}'}  # noqa: E731
        names = [t["target"] for t in detect_targets.every_root(files, include_onprem_sim=True)[0]]
        self.assertIn("3-networks/onprem-sim", names)


class Orphans(unittest.TestCase):
    ASSETS = [
        {"assetType": "compute.googleapis.com/Network", "name": "//compute.googleapis.com/projects/p/global/networks/banorte-dev-net-vpc", "displayName": "banorte-dev-net-vpc"},
        {"assetType": "cloudresourcemanager.googleapis.com/Project", "name": "//cloudresourcemanager.googleapis.com/projects/1", "displayName": "banorte-dev-app"},
        {"assetType": "dns.googleapis.com/ManagedZone", "name": "//dns.googleapis.com/projects/p/managedZones/banorte-dev-dns-private", "displayName": "banorte-dev-dns-private"},
        {"assetType": "compute.googleapis.com/Disk", "name": "//compute.googleapis.com/projects/p/zones/z/disks/d1", "displayName": "d1", "labels": {"env": "dev"}},
        {"assetType": "compute.googleapis.com/Network", "name": "//compute.googleapis.com/projects/p/global/networks/banorte-prod-net-vpc", "displayName": "banorte-prod-net-vpc"},
    ]

    def test_filtra_dev_y_descarta_lo_que_debe_quedar(self):
        found = orphans.orphans(self.ASSETS, "Project$", "^banorte-dev-dns-")
        self.assertEqual(found, [("compute.googleapis.com/Disk", "d1"), ("compute.googleapis.com/Network", "banorte-dev-net-vpc")])

    def test_sin_filtros_cuenta_todo_lo_de_dev(self):
        self.assertEqual(len(orphans.orphans(self.ASSETS)), 4)

    def test_el_nombre_no_incluye_el_proyecto(self):
        for _, name in orphans.orphans(self.ASSETS):
            self.assertNotIn("/", name)


if __name__ == "__main__":
    unittest.main()

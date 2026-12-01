import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from check_environments import problem  # noqa: E402


class CheckEnvironmentsTest(unittest.TestCase):
    def test_con_revisores_pasa(self):
        environment = {"protection_rules": [{"type": "required_reviewers", "reviewers": [{"type": "User"}]}]}
        self.assertIsNone(problem("org", environment))

    def test_inexistente_falla(self):
        self.assertIn("no existe", problem("org", None))

    def test_sin_reglas_falla(self):
        for environment in ({}, {"protection_rules": []}, {"protection_rules": None}):
            self.assertIn("no tiene revisores", problem("prod", environment))

    def test_otras_reglas_o_lista_vacia_no_bastan(self):
        for rule in ({"type": "wait_timer"}, {"type": "required_reviewers", "reviewers": []}):
            self.assertIsNotNone(problem("prod", {"protection_rules": [rule]}))


if __name__ == "__main__":
    unittest.main()

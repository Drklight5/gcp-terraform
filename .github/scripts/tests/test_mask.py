import os
import subprocess
import sys
import threading
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from mask import mask  # noqa: E402

# Valores ficticios.
ENV = {"MASK_ORG_ID": "123456789012", "MASK_BILLING_ACCOUNT": "0A1B2C-3D4E5F-6A7B8C"}


class MaskTest(unittest.TestCase):
    def assert_clean(self, text, env=ENV):
        masked = mask(text, env)
        for secret in ("123456789012", "0A1B2C-3D4E5F-6A7B8C", "0a1b2c-3d4e5f-6a7b8c"):
            self.assertNotIn(secret, masked)
        return masked

    def test_valores_exactos(self):
        text = 'google_x.y["123456789012/roles/viewer"] cuenta 0A1B2C-3D4E5F-6A7B8C'
        self.assertEqual(
            self.assert_clean(text), 'google_x.y["[ORG_ID]/roles/viewer"] cuenta [BILLING_ACCOUNT]'
        )

    def test_secretos_con_prefijo(self):
        env = {"MASK_ORG_ID": "organizations/123456789012", "MASK_BILLING_ACCOUNT": "billingAccounts/0A1B2C-3D4E5F-6A7B8C"}
        self.assert_clean("id 123456789012 y 0A1B2C-3D4E5F-6A7B8C", env)

    def test_patrones_sin_secretos_configurados(self):
        text = (
            "organizations/123456789012 billingAccounts/0A1B2C-3D4E5F-6A7B8C "
            'org_id = "123456789012" "org_id": "123456789012" 0a1b2c-3d4e5f-6a7b8c'
        )
        masked = self.assert_clean(text, {})
        self.assertIn("organizations/[ORG_ID]", masked)
        self.assertIn("billingAccounts/[BILLING_ACCOUNT]", masked)

    def test_cuenta_junto_a_guion_bajo_o_barra(self):
        self.assert_clean("x_0A1B2C-3D4E5F-6A7B8C_y /0A1B2C-3D4E5F-6A7B8C/", {})

    def test_no_altera_texto_normal(self):
        text = "module.seed.google_project.this us-central1 projects/849775 uuid 123e4567-e89b-12d3-a456-426614174000"
        self.assertEqual(mask(text, ENV), text)

    def test_entrada_estandar_linea_por_linea(self):
        script = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "mask.py")
        process = subprocess.Popen(
            [sys.executable, "-u", script],
            env={**os.environ, **ENV},
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            encoding="utf-8",
        )
        # Si la línea no saliera antes de cerrar la entrada, el temporizador evita el bloqueo.
        watchdog = threading.Timer(30, process.kill)
        watchdog.start()
        try:
            process.stdin.write("org 123456789012\n")
            process.stdin.flush()
            self.assertEqual(process.stdout.readline(), "org [ORG_ID]\n")
            rest, _ = process.communicate("cuenta 0A1B2C-3D4E5F-6A7B8C")
        finally:
            watchdog.cancel()
            process.kill()
            process.wait()
            process.stdin.close()
            process.stdout.close()
        self.assertEqual(rest, "cuenta [BILLING_ACCOUNT]")

    def test_secreto_corto_o_vacio_se_ignora(self):
        self.assertEqual(mask("abc 1", {"MASK_ORG_ID": "1", "MASK_BILLING_ACCOUNT": ""}), "abc 1")


if __name__ == "__main__":
    unittest.main()

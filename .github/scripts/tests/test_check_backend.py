import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from check_backend import has_gcs_backend, main  # noqa: E402

BACKEND = 'terraform {\n  backend "gcs" {}\n}\n'


class CheckBackendTest(unittest.TestCase):
    def run_main(self, files):
        with tempfile.TemporaryDirectory() as directory:
            for name, content in files.items():
                with open(os.path.join(directory, name), "w", encoding="utf-8") as handle:
                    handle.write(content)
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                code = main([directory])
        return code, output.getvalue()

    def test_con_backend_pasa(self):
        self.assertEqual(self.run_main({"backend.tf": BACKEND}), (0, ""))

    def test_en_cualquier_archivo_y_con_argumentos(self):
        code = 'terraform {\n  backend "gcs" {\n    prefix = "1-org"\n  }\n}\n'
        self.assertTrue(has_gcs_backend({"versions.tf": code}))

    def test_sin_backend_falla_con_error_de_una_linea(self):
        code, output = self.run_main({"main.tf": 'resource "terraform_data" "x" {}\n'})
        self.assertEqual(code, 1)
        self.assertTrue(output.startswith("Error: "))
        self.assertEqual(len(output.splitlines()), 1)

    def test_carpeta_vacia_o_inexistente_falla(self):
        self.assertEqual(self.run_main({})[0], 1)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(main(["no/existe"]), 1)

    def test_solo_cuentan_los_archivos_tf(self):
        self.assertEqual(self.run_main({"backend.tf.example": BACKEND})[0], 1)

    def test_comentado_no_cuenta(self):
        for code in (
            'terraform {\n  # backend "gcs" {}\n}\n',
            'terraform {\n  // backend "gcs" {}\n}\n',
            '/*\nterraform {\n  backend "gcs" {}\n}\n*/\n',
        ):
            self.assertFalse(has_gcs_backend({"backend.tf": code}), code)

    def test_remote_state_y_otros_backends_no_cuentan(self):
        remote_state = 'data "terraform_remote_state" "org" {\n  backend = "gcs"\n}\n'
        self.assertFalse(has_gcs_backend({"main.tf": remote_state}))
        self.assertFalse(has_gcs_backend({"backend.tf": 'terraform {\n  backend "local" {}\n}\n'}))

    def test_sin_argumento(self):
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(main([]), 2)


if __name__ == "__main__":
    unittest.main()

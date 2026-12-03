// Pruebas de integración con Terratest: cada una crea un módulo real en un proyecto
// efímero, comprueba que funciona y lo destruye (proyecto incluido).
//
// Requieren credenciales de GCP con permiso para crear proyectos y las variables:
//
//	ITEST_FOLDER_ID         carpeta donde se crean los proyectos (folders/123 o 123)
//	ITEST_BILLING_ACCOUNT   cuenta de facturación
//
// Sin ellas las pruebas se omiten, de modo que `go test` no cuesta nada por accidente.
// Mientras se use la prueba gratuita solo corren por workflow_dispatch (integration.yml).
package integration

import (
	"fmt"
	"os"
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/random"
	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/require"
)

// newOptions prepara un fixture con un proyecto de ID único (un ID borrado queda
// reservado unos 30 días, así que nunca se reutiliza).
func newOptions(t *testing.T, fixture string) (*terraform.Options, string) {
	t.Helper()

	folder := os.Getenv("ITEST_FOLDER_ID")
	billing := os.Getenv("ITEST_BILLING_ACCOUNT")
	if folder == "" || billing == "" {
		t.Skip("ITEST_FOLDER_ID e ITEST_BILLING_ACCOUNT no están definidas: prueba omitida.")
	}

	projectID := fmt.Sprintf("banorte-itest-%s", strings.ToLower(random.UniqueId()))
	options := terraform.WithDefaultRetryableErrors(t, &terraform.Options{
		TerraformDir: "fixtures/" + fixture,
		Vars: map[string]interface{}{
			"project_id":      projectID,
			"folder_id":       folder,
			"billing_account": billing,
		},
		NoColor: true,
	})
	return options, projectID
}

// run aplica el fixture y garantiza el destroy aunque la prueba falle. Devuelve las salidas.
func run(t *testing.T, fixture string) (*terraform.Options, string) {
	t.Helper()
	options, projectID := newOptions(t, fixture)
	// defer corre aunque require.* aborte la prueba.
	t.Cleanup(func() { terraform.Destroy(t, options) })
	terraform.InitAndApply(t, options)
	require.Equal(t, projectID, terraform.Output(t, options, "project_id"))
	return options, projectID
}

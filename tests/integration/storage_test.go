package integration

import (
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/gcp"
	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/require"
)

func TestStorage(t *testing.T) {
	options, _ := run(t, "storage")

	bucket := terraform.Output(t, options, "bucket_name")
	require.True(t, strings.HasPrefix(bucket, "banorte-dev-itest-"), "nombre inesperado: %s", bucket)

	// El bucket existe de verdad en GCP (no solo en el estado de Terraform).
	gcp.AssertStorageBucketExists(t, bucket)

	// Idempotencia: un segundo plan no propone cambios.
	require.Equal(t, 0, terraform.PlanExitCode(t, options), "el plan posterior al apply debería estar vacío")
}

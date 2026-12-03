package integration

import (
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/require"
)

func TestNetworkSpoke(t *testing.T) {
	options, projectID := run(t, "network_spoke")

	selfLink := terraform.Output(t, options, "network_self_link")
	require.Contains(t, selfLink, "/projects/"+projectID+"/global/networks/banorte-dev-net-vpc")

	// La VPC no crea subredes automáticas y las subredes salen con el nombre del módulo.
	require.Equal(t, "banorte-dev-net-subnet-app", strings.TrimSpace(terraform.Output(t, options, "app_subnet_name")))
	require.NotEmpty(t, terraform.Output(t, options, "gke_subnet_name"))

	// Idempotencia: un segundo plan no propone cambios.
	exit := terraform.PlanExitCode(t, options)
	require.Equal(t, 0, exit, "el plan posterior al apply debería estar vacío")
}

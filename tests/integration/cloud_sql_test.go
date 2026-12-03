package integration

import (
	"strings"
	"testing"

	"github.com/gruntwork-io/terratest/modules/terraform"
	"github.com/stretchr/testify/require"
)

func TestCloudSQL(t *testing.T) {
	options, projectID := run(t, "cloud_sql")

	instance := terraform.Output(t, options, "instance_name")
	require.Equal(t, "banorte-dev-itest-pg", instance)

	// <proyecto>:<región>:<instancia>
	require.Equal(t, projectID+":us-central1:"+instance, terraform.Output(t, options, "connection_name"))

	// Solo IP privada, dentro del rango reservado para servicios gestionados.
	ip := terraform.Output(t, options, "private_ip_address")
	require.True(t, strings.HasPrefix(ip, "10.213."), "la IP privada %s no está en el rango reservado", ip)

	require.NotEmpty(t, terraform.Output(t, options, "database_name"))
}

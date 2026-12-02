# Terraform solo crea las pruebas: el resultado lo lee el paso connectivity de
# apply.yml con gcloud y lo compara con expected_result.
#
# El origen es una IP de la subred, sin VM: así la prueba no depende de enable_test_vm.
module "connectivity_tests" {
  source = "../../../../modules/connectivity-tests"

  project_id  = local.project_id
  environment = var.environment
  labels      = local.labels

  connectivity_tests = merge(
    {
      # Entornos distintos no se hablan: ni rutas ni reglas. Debe fallar.
      dev-a-prod = {
        description     = "dev no debe llegar a prod."
        protocol        = "TCP"
        port            = 443
        expected_result = "UNREACHABLE"
        source = {
          ip_address = cidrhost(var.dev_app_cidr, 10)
          network    = "projects/${local.dev_project_id}/global/networks/banorte-dev-net-vpc"
          project_id = local.dev_project_id
        }
        destination = {
          ip_address = cidrhost(var.subnet_cidrs.primary, 10)
          network    = module.spoke.network_id
          project_id = local.project_id
        }
      }
    },
    var.enable_onprem_test ? {
      # prod llega a la VM de onprem-sim por NCC y la VPN. La VM solo acepta ICMP.
      prod-a-onprem = {
        description     = "prod debe llegar a la VM de onprem-sim."
        protocol        = "ICMP"
        expected_result = "REACHABLE"
        source = {
          ip_address = cidrhost(var.subnet_cidrs.primary, 10)
          network    = module.spoke.network_id
          project_id = local.project_id
        }
        destination = {
          instance = "projects/${local.project_id}/zones/${var.primary_region}-a/instances/banorte-onprem-sim-vm-ping"
        }
      }
    } : {}
  )
}

provider "google" {
  region                = "us-central1"
  user_project_override = true
  billing_project       = "banorte-bootstrap-seed"
}

module "vpc_sc" {
  source = "../.."

  access_policy_id = "000000000000"
  environment      = "common"
  domain           = "sec"

  # Números de proyecto (no IDs): common-security y un proyecto de aplicación.
  resources = [
    "projects/000000000001",
    "projects/000000000002",
  ]

  restricted_services = ["cloudkms.googleapis.com", "secretmanager.googleapis.com"]

  # Las cuentas de otros proyectos pueden usar las llaves de KMS y los secretos
  # del proyecto common-security (000000000001).
  ingress_policies = [
    {
      title = "kms-y-secretos-de-common-security"
      from = {
        identities = [
          "serviceAccount:app@banorte-dev-app-prj.iam.gserviceaccount.com",
        ]
      }
      to = {
        resources = ["projects/000000000001"]
        operations = [
          {
            service_name     = "cloudkms.googleapis.com"
            method_selectors = [{ method = "*" }]
          },
          {
            service_name     = "secretmanager.googleapis.com"
            method_selectors = [{ method = "*" }]
          },
        ]
      }
    },
  ]

  # Primero dry run: revisar los logs de violaciones y solo entonces poner true.
  enforce = false
}

output "mode" {
  value = module.vpc_sc.mode
}

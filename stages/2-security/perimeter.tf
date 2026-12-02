# Política de acceso de la organización (solo puede haber una sin ámbito).
resource "google_access_context_manager_access_policy" "this" {
  parent = local.parent
  title  = "banorte-landing-zone"
}

locals {
  terraform_identities = [
    for sa in values(data.terraform_remote_state.bootstrap.outputs.service_accounts) : "serviceAccount:${sa}"
  ]

  # Las cuentas de Terraform administran las llaves y los secretos desde fuera
  # del perímetro: sin esta regla, al aplicar enforce se bloquearían.
  terraform_ingress = [
    {
      title = "terraform-kms-y-secretos"
      from = {
        identities = local.terraform_identities
      }
      to = {
        resources = ["projects/${local.security_project_number}"]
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

  perimeter_resources = concat(
    ["projects/${local.security_project_number}"],
    [for n in var.prod_project_numbers : "projects/${n}"],
  )

  perimeter_ingress_policies = concat(local.terraform_ingress, var.extra_ingress_policies)
}

# Perímetro de prod en dry run. Protege KMS y Secret Manager: incluye el proyecto
# de seguridad (con las llaves y los secretos) y los proyectos de prod, que se
# agregan con prod_project_numbers en la fase 5.
module "perimeter_prod" {
  source = "../../modules/vpc-sc"

  access_policy_id = google_access_context_manager_access_policy.this.name
  environment      = "prod"
  domain           = "sec"

  resources           = local.perimeter_resources
  restricted_services = ["cloudkms.googleapis.com", "secretmanager.googleapis.com"]
  ingress_policies    = local.perimeter_ingress_policies
  enforce             = var.enforce_perimeter
}

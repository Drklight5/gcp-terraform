# Salidas de 1-org (proyecto) y de 2-security (secreto de la VPN), traducidas a
# locals: el resto de la raíz solo usa local.*.
data "terraform_remote_state" "org" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

data "terraform_remote_state" "security" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "2-security"
  }
}

locals {
  # Con project_layout = single de 1-org todas las claves apuntan al mismo proyecto.
  project_id = data.terraform_remote_state.org.outputs.project_ids["common_net_hub"]

  # ID completo del secreto (projects/<p>/secrets/<id>); el valor se carga fuera de Terraform.
  vpn_secret_id = data.terraform_remote_state.security.outputs.secret_ids["vpn-shared-secret"]
}

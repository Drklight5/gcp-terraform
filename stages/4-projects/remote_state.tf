# Único punto donde esta etapa lee otras etapas. No lee 3-networks: la etapa 3 se
# apaga y la 4 no, por eso los permisos de red van sobre el proyecto host y no por subred.
data "terraform_remote_state" "bootstrap" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "0-bootstrap"
  }
}

data "terraform_remote_state" "org" {
  backend = "gcs"

  config = {
    bucket = var.state_bucket
    prefix = "1-org"
  }
}

locals {
  # 0-bootstrap
  seed_project_id    = data.terraform_remote_state.bootstrap.outputs.seed_project_id
  workloads_sa_email = data.terraform_remote_state.bootstrap.outputs.service_accounts["workloads"]

  # 1-org
  project_layout = data.terraform_remote_state.org.outputs.project_layout # single | full
  folder_ids     = data.terraform_remote_state.org.outputs.folder_ids     # common, dev, qa, prod (folders/<id>)
  # La salida shared_vpc_host_project_ids (dev, qa, prod) existe en 1-org desde el PR #30; ya
  # no es un supuesto. Con single, los tres son banorte-common-lab. Las pruebas la simulan
  # con override_data.
  host_project_ids = data.terraform_remote_state.org.outputs.shared_vpc_host_project_ids
}

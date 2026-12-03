locals {
  labels = {
    env         = "dev"
    app         = "itest"
    owner       = "equipo-plataforma"
    cost_center = "0000"
  }
}

provider "google" {}
provider "google-beta" {}

module "base" {
  source = "../base"

  project_id      = var.project_id
  folder_id       = var.folder_id
  billing_account = var.billing_account
  labels          = local.labels
}

module "storage" {
  source = "../../../../modules/storage"

  project_id    = module.base.project_id
  environment   = "dev"
  domain        = "itest"
  name_suffix   = substr(sha1(var.project_id), 0, 8)
  location      = "us-central1"
  kms_key_id    = module.base.kms_key_id
  force_destroy = true
  labels        = local.labels
}

output "project_id" {
  value = module.base.project_id
}

output "bucket_name" {
  value = module.storage.name
}

output "kms_key_id" {
  value = module.base.kms_key_id
}

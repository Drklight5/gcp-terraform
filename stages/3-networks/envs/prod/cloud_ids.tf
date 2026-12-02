# Cloud IDS es costoso: detrás de enable_cloud_ids (false). Necesita el acceso
# privado a servicios (servicenetworking) que crea network-spoke.
module "cloud_ids" {
  source = "../../../../modules/cloud-ids"

  enable_cloud_ids     = var.enable_cloud_ids
  project_id           = local.project_id
  environment          = var.environment
  zone                 = "${var.primary_region}-a"
  network_id           = module.spoke.network_id
  mirrored_subnetworks = ["https://www.googleapis.com/compute/v1/${module.spoke.subnets["app"].id}"]

  depends_on = [module.spoke]
}

module "backup_dr" {
  source = "../../modules/backup-dr"

  project_id             = local.backup_project_id
  environment            = "common"
  domain                 = "bkp"
  location               = var.primary_region
  minimum_retention_days = var.backup_retention_days
  deletion_policy        = var.backup_deletion_policy
  labels                 = local.labels
}

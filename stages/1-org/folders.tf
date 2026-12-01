resource "google_folder" "this" {
  for_each = toset(["common", "dev", "qa", "prod"])

  display_name        = each.key
  parent              = local.parent
  deletion_protection = true
}

# Proyectos comunes y de red (los net-spoke los usa la etapa 3).
module "projects" {
  source   = "../../modules/project-factory"
  for_each = local.projects

  environment     = each.value.env
  domain          = each.value.domain
  project_id      = "banorte-${each.value.env}-${each.value.slug}${local.project_suffix}"
  folder_id       = google_folder.this[each.value.folder].folder_id
  billing_account = var.billing_account
  activate_apis   = each.value.apis
  labels          = merge(var.labels, { env = each.value.env })
}

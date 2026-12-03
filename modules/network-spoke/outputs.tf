output "network_self_link" {
  description = "Self-link de la VPC spoke."
  value       = google_compute_network.spoke.self_link
}

output "network_id" {
  description = "ID de la VPC spoke."
  value       = google_compute_network.spoke.id
}

output "subnets" {
  description = "Map de subredes por clave: app, gke y, si hay DR, dr."
  value = merge(
    {
      app = {
        id     = google_compute_subnetwork.app.id
        name   = google_compute_subnetwork.app.name
        region = google_compute_subnetwork.app.region
        cidr   = google_compute_subnetwork.app.ip_cidr_range
      }
      gke = {
        id     = google_compute_subnetwork.gke.id
        name   = google_compute_subnetwork.gke.name
        region = google_compute_subnetwork.gke.region
        cidr   = google_compute_subnetwork.gke.ip_cidr_range
      }
    },
    var.subnet_cidrs.dr != null ? {
      dr = {
        id     = google_compute_subnetwork.dr[0].id
        name   = google_compute_subnetwork.dr[0].name
        region = google_compute_subnetwork.dr[0].region
        cidr   = google_compute_subnetwork.dr[0].ip_cidr_range
      }
    } : {}
  )
}

output "gke_secondary_ranges" {
  description = "Nombres de los rangos secundarios de GKE para pods y servicios."
  value = {
    pods     = "gke-pods"
    services = "gke-services"
  }
}

output "dr_gke_secondary_ranges" {
  description = "Nombres de los rangos secundarios de la subred DR para pods y servicios del clúster GKE de respaldo; null si no se definieron."
  value = var.subnet_cidrs.dr != null && var.subnet_cidrs.dr_gke_pods != null && var.subnet_cidrs.dr_gke_services != null ? {
    pods     = "dr-gke-pods"
    services = "dr-gke-services"
  } : null
}

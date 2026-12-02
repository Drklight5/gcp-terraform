output "network_self_link" {
  description = "Self-link de la VPC spoke."
  value       = google_compute_network.spoke.self_link
}

output "network_id" {
  description = "ID de la VPC spoke."
  value       = google_compute_network.spoke.id
}

output "subnets" {
  description = "Map de subredes: id, name, region, cidr."
  value = merge(
    {
      primary = {
        id     = google_compute_subnetwork.primary.id
        name   = google_compute_subnetwork.primary.name
        region = google_compute_subnetwork.primary.region
        cidr   = google_compute_subnetwork.primary.ip_cidr_range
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

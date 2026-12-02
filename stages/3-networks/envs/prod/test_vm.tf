# VM de prueba para el DNS y el ping: se entra por IAP (la política jerárquica del
# hub permite 22 y 3389 desde IAP a las VM con la etiqueta segura admin). Sin IP
# pública y sin cuenta de servicio, como la VM de onprem-sim.
#
#   gcloud compute ssh banorte-prod-net-vm-test --tunnel-through-iap --zone <test_vm_zone> --project <host_project_id>
#   getent hosts vm.corp.local      # resuelve por el hub hasta el DNS de onprem-sim
#   ping -c 3 <vm_internal_ip de onprem-sim>
resource "google_compute_instance" "test" {
  count = var.enable_test_vm ? 1 : 0

  project      = local.project_id
  name         = "banorte-${var.environment}-net-vm-test"
  zone         = "${var.primary_region}-a"
  machine_type = "e2-micro"
  labels       = local.labels

  #checkov:skip=CKV_GCP_38:VM de prueba sin datos: el disco usa el cifrado por defecto de Google, sin CMEK.

  boot_disk {
    initialize_params {
      image = "projects/debian-cloud/global/images/family/debian-12"
      size  = 10
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = module.spoke.subnets["app"].id
    # Sin access_config: no tiene IP pública.
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  # Etiqueta segura admin (de 1-org): habilita la regla de IAP de la política jerárquica.
  params {
    resource_manager_tags = {
      (local.tag_key_id) = local.tag_value_ids["admin"]
    }
  }

  metadata = {
    block-project-ssh-keys = "true"
    enable-oslogin         = "TRUE"
  }

  can_ip_forward      = false
  deletion_protection = false
}

# Conjunto pequeño para el laboratorio (prod): GKE zonal de 1 nodo e2-medium y Cloud SQL
# db-custom-1-3840 ZONAL. No se carga solo: terraform plan -var-file=demo.tfvars
# (o copiarlo como terraform.tfvars). Antes del primer apply, revisar las cuotas del
# proyecto de servicio: CPUS_ALL_REGIONS, IN_USE_ADDRESSES, STATIC_ADDRESSES y
# NETWORK_ENDPOINT_GROUPS (ver README de la etapa).
# prod conserva deletion_protection = true: para apagar la etapa, ponerlo en false en un PR antes del destroy.
# Sin réplica de DR ni plan de Backup for GKE: se encienden aparte para el simulacro.

enable_gke       = true
enable_filestore = false # Mínimo 1 TiB: caro.

gke_regional = false
gke_zone     = "us-central1-a"
gke_node_pools = {
  default = {
    machine_type   = "e2-medium"
    disk_size_gb   = 30
    node_count     = 1
    min_node_count = 1
    max_node_count = 1
  }
}

sql_tier              = "db-custom-1-3840"
sql_availability_type = "ZONAL"
sql_disk_size_gb      = 10
enable_sql_dr_replica = false

memorystore_tier           = "BASIC"
memorystore_memory_size_gb = 1

mig_machine_type = "e2-small"
mig_min_replicas = 1
mig_max_replicas = 1

cloud_run_min_instances = 0
cloud_run_max_instances = 1

enable_gke_backup_plan = false

# Sin dominio: certificado autofirmado (curl -k).
ssl_mode = "self_signed"

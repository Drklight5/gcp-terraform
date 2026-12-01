# Estado remoto en el bucket del proyecto semilla.
# Sin bucket (primera ejecución): comentar el bloque, aplicar y ejecutar
#   terraform init -migrate-state

terraform {
  backend "gcs" {
    bucket = "banorte-bootstrap-seed-tfstate"
    prefix = "0-bootstrap"
  }
}

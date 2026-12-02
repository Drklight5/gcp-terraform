# Se usan recursos directos y no el módulo kms: este crea un solo key ring con una
# llave, y aquí hacen falta dos key rings con seis llaves cada uno. Ni los key
# rings ni las llaves se pueden borrar en Cloud KMS, así que se protegen contra
# destroy.
resource "google_kms_key_ring" "this" {
  for_each = local.regions

  project  = local.security_project_id
  name     = "banorte-common-sec-kr-${each.value}"
  location = each.key

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_kms_crypto_key" "this" {
  for_each = local.keys

  name            = "banorte-common-sec-${each.value.name}"
  key_ring        = google_kms_key_ring.this[each.value.region].id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = var.rotation_period
  labels          = local.labels

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.protection_level
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Agentes de servicio de otros proyectos (Cloud SQL, Storage, Filestore, Compute,
# GKE) que usan las llaves. Se agregan con key_members cuando existan esos proyectos.
resource "google_kms_crypto_key_iam_member" "users" {
  for_each = {
    for b in flatten([
      for k, v in local.keys : [
        for m in lookup(var.key_members, v.name, []) : { id = "${k}/${m}", key = k, member = m }
      ]
    ]) : b.id => b
  }

  crypto_key_id = google_kms_crypto_key.this[each.value.key].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = each.value.member
}

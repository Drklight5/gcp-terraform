mock_provider "google" {
  mock_resource "google_tags_tag_key" {
    defaults = {
      id = "tagKeys/111111111111"
    }
  }
}
mock_provider "google-beta" {}

variables {
  parent      = "organizations/123456789012"
  environment = "dev"
  domain      = "net"
}

run "llave_para_firewall_en_toda_la_organizacion" {
  command = plan

  assert {
    condition     = google_tags_tag_key.this[0].purpose == "GCE_FIREWALL"
    error_message = "La llave debe tener purpose GCE_FIREWALL."
  }

  assert {
    condition     = google_tags_tag_key.this[0].parent == var.parent
    error_message = "La llave debe crearse en el padre indicado."
  }

  assert {
    condition     = google_tags_tag_key.this[0].short_name == "banorte-dev-net-fw"
    error_message = "La llave no sigue la convención de nombres."
  }

  assert {
    condition     = google_tags_tag_key.this[0].purpose_data == tomap({ organization = "auto" })
    error_message = "Sin network, purpose_data debe ser organization = auto."
  }

  assert {
    condition     = toset(keys(google_tags_tag_value.this)) == toset(["web", "app", "db", "admin"])
    error_message = "Los valores por defecto deben ser web, app, db y admin."
  }

  assert {
    condition     = alltrue([for name, v in google_tags_tag_value.this : v.short_name == name])
    error_message = "El nombre corto de cada valor debe ser la llave del mapa."
  }
}

run "llave_limitada_a_una_red" {
  command = plan

  variables {
    network = "banorte-dev-net-host/banorte-dev-net-vpc"
  }

  assert {
    condition     = google_tags_tag_key.this[0].purpose_data == tomap({ network = "banorte-dev-net-host/banorte-dev-net-vpc" })
    error_message = "Con network, purpose_data debe contener solo la red."
  }
}

run "valores_personalizados" {
  command = plan

  variables {
    tag_values = { batch = "Procesos por lotes." }
  }

  assert {
    condition     = toset(keys(google_tags_tag_value.this)) == toset(["batch"])
    error_message = "tag_values debe reemplazar los valores por defecto."
  }

  assert {
    condition     = google_tags_tag_value.this["batch"].description == "Procesos por lotes."
    error_message = "La descripción debe aplicarse al valor."
  }
}

run "valores_cuelgan_de_la_llave" {
  command = apply

  assert {
    condition     = alltrue([for v in google_tags_tag_value.this : v.parent == "tagKeys/111111111111"])
    error_message = "Todos los valores deben tener como padre la llave."
  }

  assert {
    condition     = output.tag_key_id == "tagKeys/111111111111"
    error_message = "tag_key_id debe exponer el ID de la llave."
  }

  assert {
    condition     = length(output.tag_value_ids) == 4
    error_message = "Se espera un ID por cada valor."
  }
}

run "rechaza_parent_sin_prefijo" {
  command = plan

  variables {
    parent = "123456789012"
  }

  expect_failures = [var.parent]
}

run "rechaza_parent_carpeta" {
  command = plan

  variables {
    parent = "folders/123456789012"
  }

  expect_failures = [var.parent]
}

run "rechaza_network_como_self_link" {
  command = plan

  variables {
    network = "projects/banorte-dev-net-host/global/networks/banorte-dev-net-vpc"
  }

  expect_failures = [var.network]
}

run "rechaza_sin_valores" {
  command = plan

  variables {
    tag_values = {}
  }

  expect_failures = [var.tag_values]
}

run "rechaza_nombre_de_valor_invalido" {
  command = plan

  variables {
    tag_values = { "Web Server" = "Nombre con espacios." }
  }

  expect_failures = [var.tag_values]
}

run "entorno_common" {
  command = plan

  variables {
    environment = "common"
  }

  assert {
    condition     = google_tags_tag_key.this[0].short_name == "banorte-common-net-fw"
    error_message = "El entorno common debe componer banorte-common-<dominio>-fw."
  }
}

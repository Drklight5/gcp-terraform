# Lee el valor del secreto como recurso efímero: no se guarda en el estado ni en
# el plan, y solo puede pasarse a atributos de solo escritura.
#
# Es un módulo aparte porque mock_provider no admite recursos efímeros (Terraform
# 1.16): las pruebas del módulo padre lo sustituyen con override_module. Por la
# misma razón no puede ser raíz: una salida efímera no se admite en una raíz.
ephemeral "google_secret_manager_secret_version" "this" {
  secret = var.secret_id
}

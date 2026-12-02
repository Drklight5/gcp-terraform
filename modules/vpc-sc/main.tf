locals {
  policy_id = trimprefix(var.access_policy_id, "accessPolicies/")

  # Los nombres de perímetro solo admiten letras, dígitos y guion bajo.
  perimeter_name = replace("banorte_${var.environment}_${var.domain}_perimeter", "-", "_")
}

# La configuración va a spec (dry run: registra las violaciones y no bloquea).
# Con enforce = true pasa a status (aplicada) y deja de usarse spec.
# Los perímetros no admiten etiquetas.
resource "google_access_context_manager_service_perimeter" "this" {
  parent = "accessPolicies/${local.policy_id}"
  name   = "accessPolicies/${local.policy_id}/servicePerimeters/${local.perimeter_name}"
  title  = "banorte-${var.environment}-${var.domain}-perimeter"

  description    = var.description
  perimeter_type = "PERIMETER_TYPE_REGULAR"

  use_explicit_dry_run_spec = true

  dynamic "spec" {
    for_each = var.enforce ? [] : [1]

    content {
      resources           = var.resources
      restricted_services = var.restricted_services
      access_levels       = var.access_levels

      dynamic "vpc_accessible_services" {
        for_each = var.vpc_accessible_services == null ? [] : [var.vpc_accessible_services]

        content {
          enable_restriction = vpc_accessible_services.value.enable_restriction
          allowed_services   = vpc_accessible_services.value.allowed_services
        }
      }

      dynamic "ingress_policies" {
        for_each = var.ingress_policies

        content {
          title = ingress_policies.value.title

          ingress_from {
            identity_type = ingress_policies.value.from.identity_type
            identities    = ingress_policies.value.from.identities

            dynamic "sources" {
              for_each = ingress_policies.value.from.sources

              content {
                access_level = sources.value.access_level
                resource     = sources.value.resource
              }
            }
          }

          ingress_to {
            resources = ingress_policies.value.to.resources

            dynamic "operations" {
              for_each = ingress_policies.value.to.operations

              content {
                service_name = operations.value.service_name

                dynamic "method_selectors" {
                  for_each = operations.value.method_selectors

                  content {
                    method     = method_selectors.value.method
                    permission = method_selectors.value.permission
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  dynamic "status" {
    for_each = var.enforce ? [1] : []

    content {
      resources           = var.resources
      restricted_services = var.restricted_services
      access_levels       = var.access_levels

      dynamic "vpc_accessible_services" {
        for_each = var.vpc_accessible_services == null ? [] : [var.vpc_accessible_services]

        content {
          enable_restriction = vpc_accessible_services.value.enable_restriction
          allowed_services   = vpc_accessible_services.value.allowed_services
        }
      }

      dynamic "ingress_policies" {
        for_each = var.ingress_policies

        content {
          title = ingress_policies.value.title

          ingress_from {
            identity_type = ingress_policies.value.from.identity_type
            identities    = ingress_policies.value.from.identities

            dynamic "sources" {
              for_each = ingress_policies.value.from.sources

              content {
                access_level = sources.value.access_level
                resource     = sources.value.resource
              }
            }
          }

          ingress_to {
            resources = ingress_policies.value.to.resources

            dynamic "operations" {
              for_each = ingress_policies.value.to.operations

              content {
                service_name = operations.value.service_name

                dynamic "method_selectors" {
                  for_each = operations.value.method_selectors

                  content {
                    method     = method_selectors.value.method
                    permission = method_selectors.value.permission
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}

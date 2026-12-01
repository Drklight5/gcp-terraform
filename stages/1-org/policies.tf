locals {
  # Restricciones booleanas. Las dos primeras ya estaban activas en la
  # organización (se importan) y no se pueden apagar. Para las demás hay versión
  # managed de IP externa y de llaves de cuentas de servicio; el resto solo
  # existe como legacy.
  enforced_constraints = toset(concat(
    [
      "iam.disableServiceAccountKeyCreation",
      "storage.uniformBucketLevelAccess",
    ],
    var.org_policies.vm_external_ip_access ? ["compute.managed.vmExternalIpAccess"] : [],
    var.org_policies.disable_sa_key_creation ? ["iam.managed.disableServiceAccountKeyCreation"] : [],
    var.org_policies.public_access_prevention ? ["storage.publicAccessPrevention"] : [],
    var.org_policies.require_shielded_vm ? ["compute.requireShieldedVm"] : [],
  ))

  allowed_member_subjects = distinct(concat(
    flatten(values(local.group_members)),
    var.domain_restriction_members,
  ))
}

# Ya existían en la organización con enforce = true.
import {
  to = google_org_policy_policy.enforced["iam.disableServiceAccountKeyCreation"]
  id = "organizations/${var.org_id}/policies/iam.disableServiceAccountKeyCreation"
}

import {
  to = google_org_policy_policy.enforced["storage.uniformBucketLevelAccess"]
  id = "organizations/${var.org_id}/policies/storage.uniformBucketLevelAccess"
}

# Las políticas se crean después de los proyectos, que así nacen sin restricciones
# nuevas durante esta primera aplicación.
resource "google_org_policy_policy" "enforced" {
  for_each = local.enforced_constraints

  name   = "${local.parent}/policies/${each.key}"
  parent = local.parent

  spec {
    rules {
      enforce = "TRUE"
    }
  }

  depends_on = [module.projects]
}

# No existe versión managed: se usan los grupos de valores de región.
resource "google_org_policy_policy" "resource_locations" {
  count = var.org_policies.resource_locations ? 1 : 0

  name   = "${local.parent}/policies/gcp.resourceLocations"
  parent = local.parent

  spec {
    rules {
      values {
        allowed_values = ["in:us-central1-locations", "in:us-east4-locations"]
      }
    }
  }

  depends_on = [module.projects]
}

# Versión managed de iam.allowedPolicyMemberDomains: la legacy solo acepta un ID
# de cliente de Workspace o toda la organización, y esta organización no tiene
# ninguno. La managed permite además miembros individuales.
resource "google_org_policy_policy" "allowed_policy_members" {
  count = var.enable_domain_restriction ? 1 : 0

  name   = "${local.parent}/policies/iam.managed.allowedPolicyMembers"
  parent = local.parent

  spec {
    rules {
      enforce = "TRUE"
      parameters = jsonencode({
        allowedPrincipalSets  = ["//cloudresourcemanager.googleapis.com/organizations/${var.org_id}"]
        allowedMemberSubjects = local.allowed_member_subjects
      })
    }
  }

  depends_on = [module.projects, google_organization_iam_member.groups]
}

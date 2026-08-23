/*
 * The relationships the bash script wired with `az ad app permission admin-consent` (delegated) and
 * `az rest …/appRoleAssignments` (M2M) — now declarative + DR-reproducible. Referenced by logical
 * `key`. Restore-in-place: a changed grant updates the existing resource, never delete-then-recreate.
 */

# ── M2M app-role assignments (e.g. mycookies SP → ledger:geoip.resolve) ───────────────────────
locals {
  role_assignments = {
    for ra in var.app_role_assignments : "${ra.principal_key}->${ra.resource_key}:${ra.app_role_value}" => ra
  }
  delegated = { for g in var.delegated_grants : "${g.client_key}->${g.resource_key}" => g }
}

resource "azuread_app_role_assignment" "this" {
  for_each = local.role_assignments

  app_role_id         = local.approle_id_by_app_value["${each.value.resource_key}:${each.value.app_role_value}"]
  principal_object_id = azuread_service_principal.this[each.value.principal_key].object_id
  resource_object_id  = azuread_service_principal.this[each.value.resource_key].object_id
}

# ── Delegated admin-consent (each portal → ledger access_as_user) ─────────────────────────────
resource "azuread_service_principal_delegated_permission_grant" "this" {
  for_each = local.delegated

  service_principal_object_id          = azuread_service_principal.this[each.value.client_key].object_id
  resource_service_principal_object_id = azuread_service_principal.this[each.value.resource_key].object_id
  claim_values                         = split(" ", each.value.claim_values)
}

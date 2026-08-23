/*
 * Credentials: secret-less federated M2M (preferred for service→service) and — for confidential web
 * portals — a minted client secret returned as a sensitive OUTPUT (the caller writes it to Key Vault;
 * the module never touches KV). Both are ADDITIVE: adding a TF-managed credential never removes a
 * pre-existing (e.g. bash-minted) one, so no live login/M2M breaks during backport.
 */

# ── Secret-less M2M (mycookies→ledger geoip, future courier / tenant.provision) ───────────────
locals {
  federated = merge([
    for k, a in local.apps : {
      for fc in a.federated_credentials : "${k}/${fc.display_name}" => merge(fc, { app_key = k })
    }
  ]...)

  secreted = { for k, a in local.apps : k => a if a.secret_to_kv_name != null }
}

resource "azuread_application_federated_identity_credential" "this" {
  for_each = local.federated

  application_id = local.all_app_ids[each.value.app_key]
  display_name   = each.value.display_name
  issuer         = each.value.issuer
  subject        = each.value.subject
  audiences      = each.value.audiences
}

# ── Confidential portal client secret (minted here, vaulted by the caller) ────────────────────
resource "azuread_application_password" "this" {
  for_each = local.secreted

  application_id    = local.all_app_ids[each.key]
  display_name      = "terraform-managed"
  end_date_relative = each.value.secret_end_date_relative

  rotate_when_changed = {
    rotation = var.secret_rotation
  }
}

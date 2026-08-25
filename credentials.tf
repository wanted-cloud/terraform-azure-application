// Credentials for this one app: secret-less federated M2M, and (optionally) a minted client secret
// returned as a sensitive output for the caller to vault (this module never touches Key Vault).

resource "azuread_application_federated_identity_credential" "this" {
  for_each = { for fc in var.federated_credentials : fc.display_name => fc }

  application_id = azuread_application.this.id
  display_name   = each.value.display_name
  issuer         = each.value.issuer
  subject        = each.value.subject
  audiences      = each.value.audiences
}

resource "azuread_application_password" "this" {
  count = var.mint_secret ? 1 : 0

  application_id = azuread_application.this.id
  display_name   = "terraform-managed"
  # `end_date_relative` is deprecated in the azuread provider; compute an absolute
  # `end_date` instead. timestamp() is captured ONCE at create (same "relative to
  # creation" expiry semantics as the old arg). ignore_changes[end_date] then avoids
  # the perpetual-diff/rotate-every-apply trap that a bare timeadd(timestamp(),…) causes,
  # and means existing consumers' live secrets do NOT rotate on module upgrade. Intentional
  # rotation stays driven by rotate_when_changed below.
  end_date = timeadd(timestamp(), var.secret_end_date_relative)

  rotate_when_changed = {
    rotation = var.secret_rotation
  }

  lifecycle {
    ignore_changes = [end_date]
  }
}

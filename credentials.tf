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

  application_id    = azuread_application.this.id
  display_name      = "terraform-managed"
  end_date_relative = var.secret_end_date_relative

  rotate_when_changed = {
    rotation = var.secret_rotation
  }
}

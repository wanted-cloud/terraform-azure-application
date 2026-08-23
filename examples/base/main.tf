/*
 * Example: a single confidential-web portal that consents to a ledger API. This is a 1:1 building
 * block — the caller does the for_each and resolves cross-app references (here, ledger's client_id is
 * passed as a literal resource_app_id). The azuread provider selects the target tenant.
 */

module "portal" {
  source = "../.."

  display_name      = "gl-app-outlays-identity-mycookies-portal-prod-001"
  web_redirect_uris = ["https://mycookies.outlays.ws/auth/callback"]

  requested_access_token_version = 2

  # Delegated access to the ledger API (ledger's client_id + access_as_user scope id, as literals).
  required_resource_access = [{
    resource_app_id = "00000000-0000-0000-0000-000000000000" # ledger client_id
    access = [{
      id   = "11111111-1111-1111-1111-111111111111" # ledger access_as_user scope id
      type = "Scope"
    }]
  }]

  mint_secret = true
}

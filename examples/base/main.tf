/*
 * Example: a ledger API app (exposes access_as_user + a geoip service app-role), a portal client that
 * consents to it, and the M2M grant + delegated consent between them. The caller injects the azuread
 * provider for the target tenant — instantiate once per tenant for N-tenant estates.
 */

module "application" {
  source = "../.."

  applications = [
    {
      key             = "ledger"
      display_name    = "gl-app-outlays-identity-ledger-001"
      identifier_uris = ["api://outlays.ws/ledger"]
      oauth2_permission_scopes = [{
        id                         = "11111111-1111-1111-1111-111111111111" # PINNED
        value                      = "access_as_user"
        admin_consent_display_name = "Access ledger as the signed-in user"
        admin_consent_description  = "Call the ledger API as the signed-in user."
      }]
      app_roles = [{
        id           = "22222222-2222-2222-2222-222222222222" # PINNED
        value        = "ledger:geoip.resolve"
        display_name = "Resolve GeoIP (service)"
        description  = "Service peers may resolve an IP to geolocation."
      }]
    },
    {
      key               = "mycookies"
      display_name      = "gl-app-outlays-identity-mycookies-portal-001"
      web_redirect_uris = ["https://mycookies.outlays.ws/auth/callback"]
      required_resource_access = [{
        resource_app_key = "ledger"
        scope_values     = ["access_as_user"]
      }]
      secret_to_kv_name = "MYCOOKIES-PORTAL-CLIENT-SECRET"
    },
  ]

  app_role_assignments = [{
    principal_key  = "mycookies"
    resource_key   = "ledger"
    app_role_value = "ledger:geoip.resolve"
  }]

  delegated_grants = [{
    client_key   = "mycookies"
    resource_key = "ledger"
    claim_values = "access_as_user"
  }]
}

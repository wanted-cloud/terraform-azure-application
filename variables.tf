// Module variables. One `applications` entry per Entra app registration, plus the M2M app-role
// assignments and delegated admin-consents between them. Every list defaults to empty so the module
// is INERT until configured (the estate's guarded-add pattern) — a caller with no apps renders nothing.

variable "applications" {
  description = <<-EOT
    One entry per Entra app registration in THIS tenant. `key` is a stable logical name used to
    cross-reference in app_role_assignments / delegated_grants (e.g. "ledger", "clerk").

    DR-critical: `oauth2_permission_scopes[].id` and `app_roles[].id` MUST be pinned UUIDs (never
    generated at apply) so a disaster-recovery re-apply recreates byte-identical scope/role ids and
    previously-issued consents keep their shape. When backporting a live app, pin these to the ids the
    app ALREADY has (from `az ad app show`) so the import plan is empty.

    `secret_to_kv_name` (portals only) marks that this app needs a minted client secret; the module
    mints it and returns it via the `client_secrets` output under this name — the CALLER writes it to
    Key Vault (the module never touches KV).
  EOT
  type = list(object({
    key              = string
    display_name     = string
    sign_in_audience = optional(string, "AzureADMyOrg")
    identifier_uris  = optional(list(string), [])

    oauth2_permission_scopes = optional(list(object({
      id                         = string # PINNED uuid
      value                      = string
      admin_consent_display_name = string
      admin_consent_description  = string
      user_consent_display_name  = optional(string)
      user_consent_description   = optional(string)
      type                       = optional(string, "User") # User | Admin
    })), [])

    app_roles = optional(list(object({
      id                   = string # PINNED uuid
      value                = string
      display_name         = string
      description          = string
      allowed_member_types = optional(list(string), ["Application"])
    })), [])

    web_redirect_uris           = optional(list(string), [])
    public_client_redirect_uris = optional(list(string), [])
    spa_redirect_uris           = optional(list(string), [])

    # api.requested_access_token_version (Azure portal-created apps default to 2; provider default is 1).
    requested_access_token_version = optional(number)

    # Group claims for RBAC-in-token (e.g. Grafana/Argo/NetBox SSO): emits group_membership_claims +
    # matching optional_claims. Model exactly what the live app has so the import plan is empty.
    group_membership_claims = optional(list(string))
    optional_claims = optional(object({
      access_token = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
      id_token     = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
      saml2_token  = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
    }))

    # Permissions THIS app needs on another resource app. INTERNAL (greenfield-safe): resource_app_key
    # names another entry, resolved to its computed client_id + pinned scope/role ids by value. EXTERNAL:
    # resource_app_id literal (e.g. Microsoft Graph) + raw access ids.
    required_resource_access = optional(list(object({
      resource_app_key = optional(string)
      scope_values     = optional(list(string), [])
      role_values      = optional(list(string), [])
      resource_app_id  = optional(string)
      access = optional(list(object({
        id   = string
        type = string
      })), [])
    })), [])

    # Secret-less M2M: bind a workload identity (AKS pod SA) so the app gets tokens via federation.
    federated_credentials = optional(list(object({
      display_name = string
      issuer       = string
      subject      = string
      audiences    = optional(list(string), ["api://AzureADTokenExchange"])
    })), [])

    # Confidential web portals: mint a client secret, returned via `client_secrets` output for the caller to vault.
    secret_to_kv_name        = optional(string)
    secret_end_date_relative = optional(string, "4320h") # 180d
  }))
  default = []
}

variable "app_role_assignments" {
  description = "M2M app-role grants between entries (e.g. mycookies SP → ledger:geoip.resolve). Idempotent."
  type = list(object({
    principal_key  = string # caller app key (its SP is the principal)
    resource_key   = string # resource app key (owns the app-role)
    app_role_value = string # value of the app-role on the resource app
  }))
  default = []
}

variable "delegated_grants" {
  description = "Admin-consent for delegated scopes (e.g. each portal → ledger access_as_user). Restore-in-place, never delete-recreate."
  type = list(object({
    client_key   = string
    resource_key = string
    claim_values = string # space-joined scope values, e.g. "access_as_user"
  }))
  default = []
}

variable "secret_rotation" {
  description = "Bump to mint a NEW client secret additively (the previous credential stays valid until retired by hand). Keyed rotation, never a bare replace."
  type        = string
  default     = "rev1"
}

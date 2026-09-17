// One Entra application registration + its service principal. This is a 1:1 building block (like
// terraform-azure-managed-identity / -resource-group): the CALLER does the for_each over a list and
// wires any cross-app references (a client's resource_app_id, M2M app-role assignments, admin-consents)
// at the root, where module outputs are available. This module never reaches across apps.

variable "display_name" {
  description = "The application registration display name (e.g. gl-app-outlays-identity-ledger-prod-001)."
  type        = string
}

variable "sign_in_audience" {
  description = "Sign-in audience. AzureADMyOrg (single-tenant) by default."
  type        = string
  default     = "AzureADMyOrg"
}

variable "identifier_uris" {
  description = "Application ID URIs (e.g. api://outlays.ws/ledger). Empty for pure clients."
  type        = list(string)
  default     = []
}

variable "requested_access_token_version" {
  description = "api.requested_access_token_version. Portal-created apps use 2; some tenants forbid creating with 1/null."
  type        = number
  default     = null
}

variable "group_membership_claims" {
  description = "group_membership_claims (e.g. [\"SecurityGroup\"]) for group-in-token RBAC. Null to omit."
  type        = list(string)
  default     = null
}

variable "optional_claims" {
  description = "optional_claims blocks (e.g. groups in access/id/saml tokens). Null to omit."
  type = object({
    access_token = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
    id_token     = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
    saml2_token  = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
  })
  default = null
}

variable "oauth2_permission_scopes" {
  description = "Delegated scopes this app exposes (e.g. access_as_user). IDs should be PINNED for DR reproducibility."
  type = list(object({
    id                         = string
    value                      = string
    admin_consent_display_name = string
    admin_consent_description  = string
    user_consent_display_name  = optional(string)
    user_consent_description   = optional(string)
    type                       = optional(string, "User")
  }))
  default = []
}

variable "app_roles" {
  description = "App-roles this app exposes (e.g. ledger:geoip.resolve). IDs should be PINNED."
  type = list(object({
    id                   = string
    value                = string
    display_name         = string
    description          = string
    allowed_member_types = optional(list(string), ["Application"])
  }))
  default = []
}

variable "web_redirect_uris" {
  description = "Confidential web (auth-code) redirect URIs."
  type        = list(string)
  default     = []
}

variable "public_client_redirect_uris" {
  description = "Public client (PKCE) redirect URIs."
  type        = list(string)
  default     = []
}

variable "spa_redirect_uris" {
  description = "Single-page-application redirect URIs."
  type        = list(string)
  default     = []
}

variable "required_resource_access" {
  description = <<-EOT
    Permissions this app needs on other resource apps — LITERAL only (resource_app_id + raw access ids).
    The caller resolves any internal app-key → client_id before passing it in (this 1:1 module can't see
    sibling apps). E.g. a portal → ledger: resource_app_id = <ledger client_id>, access = [{ id = <scope id>, type = "Scope" }].
  EOT
  type = list(object({
    resource_app_id = string
    access = list(object({
      id   = string
      type = string
    }))
  }))
  default = []
}

variable "federated_credentials" {
  description = "Secret-less M2M: federated identity credentials (workload identity binding)."
  type = list(object({
    display_name = string
    issuer       = string
    subject      = string
    audiences    = optional(list(string), ["api://AzureADTokenExchange"])
  }))
  default = []
}

variable "mint_secret" {
  description = "Mint a client secret (confidential web portals). Returned via the sensitive `client_secret` output for the caller to vault."
  type        = bool
  default     = false
}

variable "secret_end_date_relative" {
  description = "Lifetime of the minted client secret."
  type        = string
  default     = "4320h" # 180d
}

variable "secret_rotation" {
  description = "Bump to mint a NEW secret additively (rotate_when_changed keeper)."
  type        = string
  default     = "rev1"
}

variable "app_role_assignment_required" {
  description = <<-EOT
    Require an explicit user/group assignment on the enterprise application before
    anyone can sign in.

    Off by default, which is Entra's default and what an API or a public-facing client
    wants. Turn it ON for an INTERNAL application, where the set of people who may use
    it is smaller than the set of people in the tenant: without it, a tenant member who
    learns the URL authenticates successfully and is refused later by the application's
    own checks — so every employee can reach the login and the app is the only thing
    saying no.

    With it on, the enterprise-app assignment IS the onboarding step, and it is visible
    and revocable in one place that is not application state.
  EOT
  type        = bool
  default     = false
}

<!-- BEGIN_TF_DOCS -->
# terraform-azure-application

Declarative **Entra ID (Azure AD) application registrations** and their service principals for a
single tenant — the identity half of an application (the managed-identity half lives in
`terraform-azure-managed-identity`). One `applications` list drives fully-modelled app registrations
so an estate's login / API / M2M relationships become reproducible Terraform — disaster-recovery
friendly, and importable from a live directory to an empty plan.

## Features

- **Resource & client apps** — exposed APIs (identifier URIs, delegated OAuth2 scopes, service
  app-roles) and confidential-web / public / SPA clients, all modelled from the same list.
- **N-tenant** — the module is provider-agnostic; instantiate it once per tenant with a distinct
  `azuread` provider alias (Terraform cannot `for_each` over providers).
- **Secret-less M2M** — federated identity credentials bind workloads (e.g. AKS pod service
  accounts) with no client secret; confidential portals get a minted secret returned as a
  **sensitive output** for the caller to vault (the module never writes Key Vault itself).
- **Grants** — M2M app-role assignments and delegated admin-consents between the modelled apps.
- **Import-friendly** — models the attributes real apps carry (`requested_access_token_version`,
  `group_membership_claims`, `optional_claims`, scope user-consent) so `terraform import` converges
  to an empty plan. Pin scope / app-role UUIDs for byte-identical DR re-creation.

## Resource split (by design)

App registrations are split into RESOURCE apps (expose an API — e.g. a ledger) and CLIENT apps
(portals / public clients). A client's `required_resource_access` must reference a resource app's
COMPUTED `client_id`; instances of one `for_each` resource cannot reference each other, so a
single-apply greenfield create requires two resource nodes. Imported apps use literal ids and don't
need this, but the split serves both cases uniformly.

## Table of contents

- [Requirements](#requirements)
- [Providers](#providers)
- [Variables](#inputs)
- [Outputs](#outputs)
- [Resources](#resources)
- [Usage](#usage)
- [Contributing](#contributing)

## Requirements

The following requirements are needed by this module:

- <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) (>= 1.5)

- <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) (>= 3.0)

## Providers

The following providers are used by this module:

- <a name="provider_azuread"></a> [azuread](#provider\_azuread) (>= 3.0)

## Required Inputs

No required inputs.

## Optional Inputs

The following input variables are optional (have default values):

### <a name="input_app_role_assignments"></a> [app\_role\_assignments](#input\_app\_role\_assignments)

Description: M2M app-role grants between entries (e.g. mycookies SP → ledger:geoip.resolve). Idempotent.

Type:

```hcl
list(object({
    principal_key  = string # caller app key (its SP is the principal)
    resource_key   = string # resource app key (owns the app-role)
    app_role_value = string # value of the app-role on the resource app
  }))
```

Default: `[]`

### <a name="input_applications"></a> [applications](#input\_applications)

Description: One entry per Entra app registration in THIS tenant. `key` is a stable logical name used to  
cross-reference in app\_role\_assignments / delegated\_grants (e.g. "ledger", "clerk").

DR-critical: `oauth2_permission_scopes[].id` and `app_roles[].id` MUST be pinned UUIDs (never  
generated at apply) so a disaster-recovery re-apply recreates byte-identical scope/role ids and  
previously-issued consents keep their shape. When backporting a live app, pin these to the ids the  
app ALREADY has (from `az ad app show`) so the import plan is empty.

`secret_to_kv_name` (portals only) marks that this app needs a minted client secret; the module  
mints it and returns it via the `client_secrets` output under this name — the CALLER writes it to  
Key Vault (the module never touches KV).

Type:

```hcl
list(object({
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
```

Default: `[]`

### <a name="input_delegated_grants"></a> [delegated\_grants](#input\_delegated\_grants)

Description: Admin-consent for delegated scopes (e.g. each portal → ledger access\_as\_user). Restore-in-place, never delete-recreate.

Type:

```hcl
list(object({
    client_key   = string
    resource_key = string
    claim_values = string # space-joined scope values, e.g. "access_as_user"
  }))
```

Default: `[]`

### <a name="input_metadata"></a> [metadata](#input\_metadata)

Description: Metadata definitions for the module, this is optional construct allowing override of the module defaults defintions of validation expressions, error messages, resource timeouts and default tags.

Type:

```hcl
object({
    resource_timeouts = optional(
      map(
        object({
          create = optional(string, "30m")
          read   = optional(string, "5m")
          update = optional(string, "30m")
          delete = optional(string, "30m")
        })
      ), {}
    )
    tags                     = optional(map(string), {})
    validator_error_messages = optional(map(string), {})
    validator_expressions    = optional(map(string), {})
  })
```

Default: `{}`

### <a name="input_secret_rotation"></a> [secret\_rotation](#input\_secret\_rotation)

Description: Bump to mint a NEW client secret additively (the previous credential stays valid until retired by hand). Keyed rotation, never a bare replace.

Type: `string`

Default: `"rev1"`

## Outputs

The following outputs are exported:

### <a name="output_application_object_ids"></a> [application\_object\_ids](#output\_application\_object\_ids)

Description: Logical app key → application object id (the value to `terraform import` a live app against).

### <a name="output_client_ids"></a> [client\_ids](#output\_client\_ids)

Description: Logical app key → Entra application (client) id.

### <a name="output_client_secret_names"></a> [client\_secret\_names](#output\_client\_secret\_names)

Description: The set of secret\_to\_kv\_name values that carry a minted secret (for the caller's for\_each).

### <a name="output_client_secrets"></a> [client\_secrets](#output\_client\_secrets)

Description: secret\_to\_kv\_name → minted client secret value. The caller writes these to Key Vault.

### <a name="output_service_principal_object_ids"></a> [service\_principal\_object\_ids](#output\_service\_principal\_object\_ids)

Description: Logical app key → service-principal object id.

## Resources

The following resources are used by this module:

- [azuread_app_role_assignment.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/app_role_assignment) (resource)
- [azuread_application.client_app](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application) (resource)
- [azuread_application.resource_app](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application) (resource)
- [azuread_application_federated_identity_credential.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_federated_identity_credential) (resource)
- [azuread_application_password.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_password) (resource)
- [azuread_service_principal.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal) (resource)
- [azuread_service_principal_delegated_permission_grant.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal_delegated_permission_grant) (resource)

## Usage

> For more detailed examples navigate to `examples` folder of this repository.

Module was also published via Terraform Registry and can be used as a module from the registry.

```hcl
module "example" {
  source  = "wanted-cloud/..."
  version = "x.y.z"
}
```

### Basic usage example

The minimal usage for the module is as follows:

```hcl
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
```
## Contributing

_Contributions are welcomed and must follow [Code of Conduct](https://github.com/wanted-cloud/.github?tab=coc-ov-file) and common [Contributions guidelines](https://github.com/wanted-cloud/.github/blob/main/docs/CONTRIBUTING.md)._

> If you'd like to report security issue please follow [security guidelines](https://github.com/wanted-cloud/.github?tab=security-ov-file).
---
<sup><sub>_2025 &copy; All rights reserved - WANTED.solutions s.r.o._</sub></sup>
<!-- END_TF_DOCS -->
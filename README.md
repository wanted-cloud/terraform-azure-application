<!-- BEGIN_TF_DOCS -->
# terraform-azure-application

Declarative **Entra ID (Azure AD) application registration** and its service principal — the identity
half of an application (the managed-identity half lives in `terraform-azure-managed-identity`). A 1:1
building block: the caller does the `for_each` over a list of apps and wires cross-app references at
the root, so an estate's login / API / M2M relationships become reproducible Terraform — disaster-
recovery friendly, and importable from a live directory to an empty plan.

## Features

- **Any app shape** — exposed API (identifier URIs, delegated OAuth2 scopes, service app-roles) and/or
  confidential-web / public / SPA client, all from one resource.
- **N-tenant** — provider-agnostic; the caller instantiates it once per tenant with a distinct
  `azuread` provider alias (Terraform cannot `for_each` over providers).
- **Secret-less M2M** — federated identity credentials bind workloads with no client secret; confidential
  portals get a minted secret returned as a **sensitive output** for the caller to vault (never writes KV).
- **Import-friendly** — models `requested_access_token_version`, `group_membership_claims`,
  `optional_claims`, and scope user-consent so `terraform import` converges to an empty plan. Pin
  scope / app-role UUIDs for byte-identical DR re-creation.

Cross-app relationships (a client's `required_resource_access` → a resource app's client\_id, M2M
app-role assignments, delegated admin-consents) are the CALLER's job — resolve them at the root where
every app's outputs are available. Use literal `resource_app_id` values in `required_resource_access`.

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

The following input variables are required:

### <a name="input_display_name"></a> [display\_name](#input\_display\_name)

Description: The application registration display name (e.g. gl-app-outlays-identity-ledger-prod-001).

Type: `string`

## Optional Inputs

The following input variables are optional (have default values):

### <a name="input_app_role_assignment_required"></a> [app\_role\_assignment\_required](#input\_app\_role\_assignment\_required)

Description: Require an explicit user/group assignment on the enterprise application before  
anyone can sign in.

Off by default, which is Entra's default and what an API or a public-facing client  
wants. Turn it ON for an INTERNAL application, where the set of people who may use  
it is smaller than the set of people in the tenant: without it, a tenant member who  
learns the URL authenticates successfully and is refused later by the application's  
own checks — so every employee can reach the login and the app is the only thing  
saying no.

With it on, the enterprise-app assignment IS the onboarding step, and it is visible  
and revocable in one place that is not application state.

Type: `bool`

Default: `false`

### <a name="input_app_roles"></a> [app\_roles](#input\_app\_roles)

Description: App-roles this app exposes (e.g. ledger:geoip.resolve). IDs should be PINNED.

Type:

```hcl
list(object({
    id                   = string
    value                = string
    display_name         = string
    description          = string
    allowed_member_types = optional(list(string), ["Application"])
  }))
```

Default: `[]`

### <a name="input_federated_credentials"></a> [federated\_credentials](#input\_federated\_credentials)

Description: Secret-less M2M: federated identity credentials (workload identity binding).

Type:

```hcl
list(object({
    display_name = string
    issuer       = string
    subject      = string
    audiences    = optional(list(string), ["api://AzureADTokenExchange"])
  }))
```

Default: `[]`

### <a name="input_group_membership_claims"></a> [group\_membership\_claims](#input\_group\_membership\_claims)

Description: group\_membership\_claims (e.g. ["SecurityGroup"]) for group-in-token RBAC. Null to omit.

Type: `list(string)`

Default: `null`

### <a name="input_identifier_uris"></a> [identifier\_uris](#input\_identifier\_uris)

Description: Application ID URIs (e.g. api://outlays.ws/ledger). Empty for pure clients.

Type: `list(string)`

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

### <a name="input_mint_secret"></a> [mint\_secret](#input\_mint\_secret)

Description: Mint a client secret (confidential web portals). Returned via the sensitive `client_secret` output for the caller to vault.

Type: `bool`

Default: `false`

### <a name="input_oauth2_permission_scopes"></a> [oauth2\_permission\_scopes](#input\_oauth2\_permission\_scopes)

Description: Delegated scopes this app exposes (e.g. access\_as\_user). IDs should be PINNED for DR reproducibility.

Type:

```hcl
list(object({
    id                         = string
    value                      = string
    admin_consent_display_name = string
    admin_consent_description  = string
    user_consent_display_name  = optional(string)
    user_consent_description   = optional(string)
    type                       = optional(string, "User")
  }))
```

Default: `[]`

### <a name="input_optional_claims"></a> [optional\_claims](#input\_optional\_claims)

Description: optional\_claims blocks (e.g. groups in access/id/saml tokens). Null to omit.

Type:

```hcl
object({
    access_token = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
    id_token     = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
    saml2_token  = optional(list(object({ name = string, source = optional(string), essential = optional(bool, false), additional_properties = optional(list(string), []) })), [])
  })
```

Default: `null`

### <a name="input_public_client_redirect_uris"></a> [public\_client\_redirect\_uris](#input\_public\_client\_redirect\_uris)

Description: Public client (PKCE) redirect URIs.

Type: `list(string)`

Default: `[]`

### <a name="input_requested_access_token_version"></a> [requested\_access\_token\_version](#input\_requested\_access\_token\_version)

Description: api.requested\_access\_token\_version. Portal-created apps use 2; some tenants forbid creating with 1/null.

Type: `number`

Default: `null`

### <a name="input_required_resource_access"></a> [required\_resource\_access](#input\_required\_resource\_access)

Description: Permissions this app needs on other resource apps — LITERAL only (resource\_app\_id + raw access ids).  
The caller resolves any internal app-key → client\_id before passing it in (this 1:1 module can't see  
sibling apps). E.g. a portal → ledger: resource\_app\_id = <ledger client\_id>, access = [{ id = <scope id>, type = "Scope" }].

Type:

```hcl
list(object({
    resource_app_id = string
    access = list(object({
      id   = string
      type = string
    }))
  }))
```

Default: `[]`

### <a name="input_secret_end_date_relative"></a> [secret\_end\_date\_relative](#input\_secret\_end\_date\_relative)

Description: Lifetime of the minted client secret.

Type: `string`

Default: `"4320h"`

### <a name="input_secret_rotation"></a> [secret\_rotation](#input\_secret\_rotation)

Description: Bump to mint a NEW secret additively (rotate\_when\_changed keeper).

Type: `string`

Default: `"rev1"`

### <a name="input_sign_in_audience"></a> [sign\_in\_audience](#input\_sign\_in\_audience)

Description: Sign-in audience. AzureADMyOrg (single-tenant) by default.

Type: `string`

Default: `"AzureADMyOrg"`

### <a name="input_spa_redirect_uris"></a> [spa\_redirect\_uris](#input\_spa\_redirect\_uris)

Description: Single-page-application redirect URIs.

Type: `list(string)`

Default: `[]`

### <a name="input_web_redirect_uris"></a> [web\_redirect\_uris](#input\_web\_redirect\_uris)

Description: Confidential web (auth-code) redirect URIs.

Type: `list(string)`

Default: `[]`

## Outputs

The following outputs are exported:

### <a name="output_application_id"></a> [application\_id](#output\_application\_id)

Description: The application resource id (/applications/<object\_id>) — used to attach credentials.

### <a name="output_client_id"></a> [client\_id](#output\_client\_id)

Description: The application (client) id.

### <a name="output_client_secret"></a> [client\_secret](#output\_client\_secret)

Description: The minted client secret (null unless mint\_secret = true). The caller writes this to Key Vault.

### <a name="output_object_id"></a> [object\_id](#output\_object\_id)

Description: The application object id.

### <a name="output_service_principal_object_id"></a> [service\_principal\_object\_id](#output\_service\_principal\_object\_id)

Description: The service-principal object id (principal/resource for app-role assignments + consents).

## Resources

The following resources are used by this module:

- [azuread_application.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application) (resource)
- [azuread_application_federated_identity_credential.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_federated_identity_credential) (resource)
- [azuread_application_password.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/application_password) (resource)
- [azuread_service_principal.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/service_principal) (resource)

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
```
## Contributing

_Contributions are welcomed and must follow [Code of Conduct](https://github.com/wanted-cloud/.github?tab=coc-ov-file) and common [Contributions guidelines](https://github.com/wanted-cloud/.github/blob/main/docs/CONTRIBUTING.md)._

> If you'd like to report security issue please follow [security guidelines](https://github.com/wanted-cloud/.github?tab=security-ov-file).
---
<sup><sub>_2025 &copy; All rights reserved - WANTED.solutions s.r.o._</sub></sup>
<!-- END_TF_DOCS -->
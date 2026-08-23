/*
 * # terraform-azure-application
 *
 * Declarative **Entra ID (Azure AD) application registrations** and their service principals for a
 * single tenant — the identity half of an application (the managed-identity half lives in
 * `terraform-azure-managed-identity`). One `applications` list drives fully-modelled app registrations
 * so an estate's login / API / M2M relationships become reproducible Terraform — disaster-recovery
 * friendly, and importable from a live directory to an empty plan.
 *
 * ## Features
 *
 * - **Resource & client apps** — exposed APIs (identifier URIs, delegated OAuth2 scopes, service
 *   app-roles) and confidential-web / public / SPA clients, all modelled from the same list.
 * - **N-tenant** — the module is provider-agnostic; instantiate it once per tenant with a distinct
 *   `azuread` provider alias (Terraform cannot `for_each` over providers).
 * - **Secret-less M2M** — federated identity credentials bind workloads (e.g. AKS pod service
 *   accounts) with no client secret; confidential portals get a minted secret returned as a
 *   **sensitive output** for the caller to vault (the module never writes Key Vault itself).
 * - **Grants** — M2M app-role assignments and delegated admin-consents between the modelled apps.
 * - **Import-friendly** — models the attributes real apps carry (`requested_access_token_version`,
 *   `group_membership_claims`, `optional_claims`, scope user-consent) so `terraform import` converges
 *   to an empty plan. Pin scope / app-role UUIDs for byte-identical DR re-creation.
 *
 * ## Resource split (by design)
 *
 * App registrations are split into RESOURCE apps (expose an API — e.g. a ledger) and CLIENT apps
 * (portals / public clients). A client's `required_resource_access` must reference a resource app's
 * COMPUTED `client_id`; instances of one `for_each` resource cannot reference each other, so a
 * single-apply greenfield create requires two resource nodes. Imported apps use literal ids and don't
 * need this, but the split serves both cases uniformly.
 */

locals {
  apps = { for a in var.applications : a.key => a }

  # An app is a RESOURCE app if it exposes an API (scopes/roles); otherwise it's a CLIENT app (the
  # complement) — so every app renders exactly once, including "bare" apps that only declare
  # required_resource_access (e.g. an MCP client with no redirect yet).
  resource_apps = { for k, a in local.apps : k => a if length(a.oauth2_permission_scopes) > 0 || length(a.app_roles) > 0 }
  client_apps   = { for k, a in local.apps : k => a if !(length(a.oauth2_permission_scopes) > 0 || length(a.app_roles) > 0) }

  # Pinned scope/app-role ids by "appKey:value" (pure vars → no resource dependency, no cycle).
  scope_id_by_app_value   = merge([for k, a in local.apps : { for s in a.oauth2_permission_scopes : "${k}:${s.value}" => s.id }]...)
  approle_id_by_app_value = merge([for k, a in local.apps : { for r in a.app_roles : "${k}:${r.value}" => r.id }]...)

  all_object_ids = merge(
    { for k, a in azuread_application.resource_app : k => a.object_id },
    { for k, a in azuread_application.client_app : k => a.object_id },
  )
  all_client_ids = merge(
    { for k, a in azuread_application.resource_app : k => a.client_id },
    { for k, a in azuread_application.client_app : k => a.client_id },
  )
  # The application resource `id` ("/applications/<objectId>") that credentials attach to.
  all_app_ids = merge(
    { for k, a in azuread_application.resource_app : k => a.id },
    { for k, a in azuread_application.client_app : k => a.id },
  )
}

# ── RESOURCE apps (expose an API: identifier URI + delegated scopes + service app-roles) ──────
resource "azuread_application" "resource_app" {
  for_each = local.resource_apps

  display_name            = each.value.display_name
  sign_in_audience        = each.value.sign_in_audience
  identifier_uris         = each.value.identifier_uris
  group_membership_claims = each.value.group_membership_claims

  dynamic "optional_claims" {
    for_each = each.value.optional_claims != null ? [each.value.optional_claims] : []
    content {
      dynamic "access_token" {
        for_each = optional_claims.value.access_token
        content {
          name                  = access_token.value.name
          source                = access_token.value.source
          essential             = access_token.value.essential
          additional_properties = access_token.value.additional_properties
        }
      }
      dynamic "id_token" {
        for_each = optional_claims.value.id_token
        content {
          name                  = id_token.value.name
          source                = id_token.value.source
          essential             = id_token.value.essential
          additional_properties = id_token.value.additional_properties
        }
      }
      dynamic "saml2_token" {
        for_each = optional_claims.value.saml2_token
        content {
          name                  = saml2_token.value.name
          source                = saml2_token.value.source
          essential             = saml2_token.value.essential
          additional_properties = saml2_token.value.additional_properties
        }
      }
    }
  }

  dynamic "api" {
    for_each = length(each.value.oauth2_permission_scopes) > 0 || each.value.requested_access_token_version != null ? [1] : []
    content {
      requested_access_token_version = each.value.requested_access_token_version
      dynamic "oauth2_permission_scope" {
        for_each = { for s in each.value.oauth2_permission_scopes : s.value => s }
        content {
          id                         = oauth2_permission_scope.value.id
          value                      = oauth2_permission_scope.value.value
          type                       = oauth2_permission_scope.value.type
          admin_consent_display_name = oauth2_permission_scope.value.admin_consent_display_name
          admin_consent_description  = oauth2_permission_scope.value.admin_consent_description
          user_consent_display_name  = oauth2_permission_scope.value.user_consent_display_name
          user_consent_description   = oauth2_permission_scope.value.user_consent_description
          enabled                    = true
        }
      }
    }
  }

  dynamic "app_role" {
    for_each = { for r in each.value.app_roles : r.value => r }
    content {
      id                   = app_role.value.id
      value                = app_role.value.value
      display_name         = app_role.value.display_name
      description          = app_role.value.description
      allowed_member_types = app_role.value.allowed_member_types
      enabled              = true
    }
  }

  # A resource app can ALSO consume other APIs (e.g. ledger → Microsoft Graph User.Read). Only the
  # EXTERNAL/literal form (resource_app_id + raw access) is supported here — a resource app cannot use
  # resource_app_key (that would self-reference azuread_application.resource_app → a for_each cycle).
  dynamic "required_resource_access" {
    for_each = { for rra in each.value.required_resource_access : rra.resource_app_id => rra if rra.resource_app_id != null }
    content {
      resource_app_id = required_resource_access.value.resource_app_id
      dynamic "resource_access" {
        for_each = required_resource_access.value.access
        content {
          id   = resource_access.value.id
          type = resource_access.value.type
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [owners] # portal-side owner edits must not thrash a live app
  }
}

# ── CLIENT apps (portals: web redirect + required_resource_access; MCP: public_client) ────────
resource "azuread_application" "client_app" {
  for_each = local.client_apps

  display_name            = each.value.display_name
  sign_in_audience        = each.value.sign_in_audience
  group_membership_claims = each.value.group_membership_claims

  # api block only to carry requested_access_token_version (portal-created apps default to 2).
  dynamic "api" {
    for_each = each.value.requested_access_token_version != null ? [1] : []
    content {
      requested_access_token_version = each.value.requested_access_token_version
    }
  }

  dynamic "optional_claims" {
    for_each = each.value.optional_claims != null ? [each.value.optional_claims] : []
    content {
      dynamic "access_token" {
        for_each = optional_claims.value.access_token
        content {
          name                  = access_token.value.name
          source                = access_token.value.source
          essential             = access_token.value.essential
          additional_properties = access_token.value.additional_properties
        }
      }
      dynamic "id_token" {
        for_each = optional_claims.value.id_token
        content {
          name                  = id_token.value.name
          source                = id_token.value.source
          essential             = id_token.value.essential
          additional_properties = id_token.value.additional_properties
        }
      }
      dynamic "saml2_token" {
        for_each = optional_claims.value.saml2_token
        content {
          name                  = saml2_token.value.name
          source                = saml2_token.value.source
          essential             = saml2_token.value.essential
          additional_properties = saml2_token.value.additional_properties
        }
      }
    }
  }

  dynamic "web" {
    for_each = length(each.value.web_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = each.value.web_redirect_uris
    }
  }

  dynamic "public_client" {
    for_each = length(each.value.public_client_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = each.value.public_client_redirect_uris
    }
  }

  dynamic "single_page_application" {
    for_each = length(each.value.spa_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = each.value.spa_redirect_uris
    }
  }

  dynamic "required_resource_access" {
    for_each = {
      for rra in each.value.required_resource_access :
      coalesce(rra.resource_app_key, rra.resource_app_id) => rra
    }
    content {
      resource_app_id = required_resource_access.value.resource_app_key != null ? azuread_application.resource_app[required_resource_access.value.resource_app_key].client_id : required_resource_access.value.resource_app_id
      dynamic "resource_access" {
        for_each = concat(
          [for v in required_resource_access.value.scope_values : { id = local.scope_id_by_app_value["${required_resource_access.value.resource_app_key}:${v}"], type = "Scope" }],
          [for v in required_resource_access.value.role_values : { id = local.approle_id_by_app_value["${required_resource_access.value.resource_app_key}:${v}"], type = "Role" }],
          required_resource_access.value.access,
        )
        content {
          id   = resource_access.value.id
          type = resource_access.value.type
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [owners]
  }
}

# ── One service principal per app (union of resource + client apps) ───────────────────────────
resource "azuread_service_principal" "this" {
  for_each  = local.apps
  client_id = local.all_client_ids[each.key]

  lifecycle {
    ignore_changes = [tags]
  }
}

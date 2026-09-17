/*
 * # terraform-azure-application
 *
 * Declarative **Entra ID (Azure AD) application registration** and its service principal — the identity
 * half of an application (the managed-identity half lives in `terraform-azure-managed-identity`). A 1:1
 * building block: the caller does the `for_each` over a list of apps and wires cross-app references at
 * the root, so an estate's login / API / M2M relationships become reproducible Terraform — disaster-
 * recovery friendly, and importable from a live directory to an empty plan.
 *
 * ## Features
 *
 * - **Any app shape** — exposed API (identifier URIs, delegated OAuth2 scopes, service app-roles) and/or
 *   confidential-web / public / SPA client, all from one resource.
 * - **N-tenant** — provider-agnostic; the caller instantiates it once per tenant with a distinct
 *   `azuread` provider alias (Terraform cannot `for_each` over providers).
 * - **Secret-less M2M** — federated identity credentials bind workloads with no client secret; confidential
 *   portals get a minted secret returned as a **sensitive output** for the caller to vault (never writes KV).
 * - **Import-friendly** — models `requested_access_token_version`, `group_membership_claims`,
 *   `optional_claims`, and scope user-consent so `terraform import` converges to an empty plan. Pin
 *   scope / app-role UUIDs for byte-identical DR re-creation.
 *
 * Cross-app relationships (a client's `required_resource_access` → a resource app's client_id, M2M
 * app-role assignments, delegated admin-consents) are the CALLER's job — resolve them at the root where
 * every app's outputs are available. Use literal `resource_app_id` values in `required_resource_access`.
 */

resource "azuread_application" "this" {
  display_name            = var.display_name
  sign_in_audience        = var.sign_in_audience
  identifier_uris         = var.identifier_uris
  group_membership_claims = var.group_membership_claims

  dynamic "api" {
    for_each = length(var.oauth2_permission_scopes) > 0 || var.requested_access_token_version != null ? [1] : []
    content {
      requested_access_token_version = var.requested_access_token_version
      dynamic "oauth2_permission_scope" {
        for_each = { for s in var.oauth2_permission_scopes : s.value => s }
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
    for_each = { for r in var.app_roles : r.value => r }
    content {
      id                   = app_role.value.id
      value                = app_role.value.value
      display_name         = app_role.value.display_name
      description          = app_role.value.description
      allowed_member_types = app_role.value.allowed_member_types
      enabled              = true
    }
  }

  dynamic "web" {
    for_each = length(var.web_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = var.web_redirect_uris
    }
  }

  dynamic "public_client" {
    for_each = length(var.public_client_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = var.public_client_redirect_uris
    }
  }

  dynamic "single_page_application" {
    for_each = length(var.spa_redirect_uris) > 0 ? [1] : []
    content {
      redirect_uris = var.spa_redirect_uris
    }
  }

  dynamic "optional_claims" {
    for_each = var.optional_claims != null ? [var.optional_claims] : []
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

  dynamic "required_resource_access" {
    for_each = { for rra in var.required_resource_access : rra.resource_app_id => rra }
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
    ignore_changes = [owners]
  }
}

resource "azuread_service_principal" "this" {
  client_id                    = azuread_application.this.client_id
  app_role_assignment_required = var.app_role_assignment_required

  lifecycle {
    ignore_changes = [tags]
  }
}

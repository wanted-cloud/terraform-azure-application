// Outputs for this one app. The caller consumes client_id (gitops / cross-app required_resource_access),
// service_principal_object_id (RBAC, M2M grants, admin-consents), and — when mint_secret = true —
// client_secret (sensitive; the caller writes it to Key Vault).

output "client_id" {
  description = "The application (client) id."
  value       = azuread_application.this.client_id
}

output "object_id" {
  description = "The application object id."
  value       = azuread_application.this.object_id
}

output "application_id" {
  description = "The application resource id (/applications/<object_id>) — used to attach credentials."
  value       = azuread_application.this.id
}

output "service_principal_object_id" {
  description = "The service-principal object id (principal/resource for app-role assignments + consents)."
  value       = azuread_service_principal.this.object_id
}

output "client_secret" {
  description = "The minted client secret (null unless mint_secret = true). The caller writes this to Key Vault."
  value       = var.mint_secret ? azuread_application_password.this[0].value : null
  sensitive   = true
}

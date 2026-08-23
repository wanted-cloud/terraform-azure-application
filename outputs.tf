// Module outputs. The caller consumes client_ids (gitops wiring) + sp_object_ids (RBAC / platform-admin
// oid) and, crucially, `client_secrets` — the minted portal secrets the caller writes to Key Vault
// (kept out of the module so the KV destination stays estate-specific). Secrets are sensitive.

output "client_ids" {
  description = "Logical app key → Entra application (client) id."
  value       = local.all_client_ids
}

output "service_principal_object_ids" {
  description = "Logical app key → service-principal object id."
  value       = { for k, sp in azuread_service_principal.this : k => sp.object_id }
}

output "application_object_ids" {
  description = "Logical app key → application object id (the value to `terraform import` a live app against)."
  value       = local.all_object_ids
}

output "client_secrets" {
  description = "secret_to_kv_name → minted client secret value. The caller writes these to Key Vault."
  value       = { for k, a in local.secreted : a.secret_to_kv_name => azuread_application_password.this[k].value }
  sensitive   = true
}

# The KV secret NAMES only (non-sensitive) — so the caller can `for_each` over them to write KV
# (for_each cannot iterate a sensitive map; the sensitive value is looked up in the resource body).
output "client_secret_names" {
  description = "The set of secret_to_kv_name values that carry a minted secret (for the caller's for_each)."
  value       = toset([for a in local.secreted : a.secret_to_kv_name])
}

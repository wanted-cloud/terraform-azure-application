/*
 * Provider requirements. This module is azuread-only and TENANT-AGNOSTIC: it uses whichever
 * `azuread` provider the caller injects (`providers = { azuread = azuread.<tenant> }`), so one
 * definition serves N tenants — the caller instantiates it once per tenant. It deliberately does
 * NOT write Key Vault (that destination is estate-specific); the minted secret is a sensitive output
 * for the caller to vault.
 */
terraform {
  required_version = ">= 1.5"
  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = ">= 3.0"
    }
  }
}

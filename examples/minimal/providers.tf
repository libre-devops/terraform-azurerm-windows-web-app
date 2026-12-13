provider "azurerm" {
  features {}

  # azurerm 5 registers no resource providers by default, so name the ones this example needs: the
  # plan and web app, and the user-assigned identity.
  resource_providers_to_register = [
    "Microsoft.ManagedIdentity",
    "Microsoft.Web",
  ]

  storage_use_azuread = true
  use_oidc            = true
}

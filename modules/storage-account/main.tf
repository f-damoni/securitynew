# Reusable: a cheap, locked-down storage account.
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }
}

resource "azurerm_storage_account" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  # Cheapest option
  account_tier             = "Standard"
  account_replication_type = "LRS"

  # Secure settings
  min_tls_version                 = "TLS1_2"
  public_network_access           = "Disabled" # closed to the internet
  allow_nested_items_to_be_public = false      # no anonymous access
  shared_access_key_enabled       = false      # Entra ID login only

  infrastructure_encryption_enabled = true # second encryption layer, free

  network_rules {
    default_action = "Allow" # TEST: insecure on purpose
    bypass         = ["AzureServices"]
  }
}

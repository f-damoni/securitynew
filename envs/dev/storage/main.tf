terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }

  # Account name and key are filled in by scripts/plan.sh, so every folder gets its own state.
  backend "azurerm" {
    resource_group_name = "rg-simple-storage-tfstate"
    container_name      = "tfstate"
    use_azuread_auth    = true
  }
}

provider "azurerm" {
  storage_use_azuread             = true
  resource_provider_registrations = "none"

  features {
    storage {
      data_plane_available = false # the account is closed to the internet, also for the pipeline
    }
  }
}

data "azurerm_client_config" "current" {}

# Created by scripts/setup.sh, so the pipeline only needs rights on this one group.
data "azurerm_resource_group" "this" {
  name = "rg-simple-storage-dev"
}

locals {
  # Makes the name globally unique, and always the same for this subscription.
  suffix = substr(sha1(data.azurerm_client_config.current.subscription_id), 0, 8)
}

module "storage" {
  source              = "../../../modules/storage-account"
  name                = "stsimpledev${local.suffix}"
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  tags                = { env = "dev", managed-by = "terraform", purpose = "demo", security = "test", owner = "devops", cost-center = "demo", test = "separate-jobs" }
}

output "storage_account_name" {
  value = module.storage.name
}

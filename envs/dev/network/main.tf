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
  resource_provider_registrations = "none"
  features {}
}

# Created by setup.sh, so the pipeline only needs rights on this one group.
data "azurerm_resource_group" "this" {
  name = "rg-simple-storage-dev"
}

module "network" {
  source              = "../../../modules/network"
  name                = "vnet-simple-dev"
  resource_group_name = data.azurerm_resource_group.this.name
  location            = data.azurerm_resource_group.this.location
  address_space       = "10.0.0.0/16"
  tags                = { env = "dev", managed-by = "terraform", owner = "devops", purpose = "demo", cost-center = "demo", test = "single-check" }
}

output "subnet_id" {
  value = module.network.subnet_id
}

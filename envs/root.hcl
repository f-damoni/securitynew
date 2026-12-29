# WRITTEN ONCE, USED BY EVERY FOLDER
# Terragrunt adds this to each part, so the parts do not repeat it.

terraform_binary = "terraform"

locals {
  # The settings of the environment, for example dev/env.hcl.
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # This folder, for example dev/network. The replace makes it the same on Windows and Linux.
  part = replace(path_relative_to_include(), "\\", "/")

  # Where Terraform keeps its record (state). Every folder gets its own file, for example envs/dev/network.tfstate.
  azure_state = <<-EOT
    backend "azurerm" {
      resource_group_name  = "rg-simple-storage-tfstate"
      storage_account_name = "${get_env("STATE_ACCOUNT", "")}"
      container_name       = "tfstate"
      key                  = "envs/${local.part}.tfstate"
      use_azuread_auth     = true
    }
  EOT

  # Only for the first plan of a new folder: there is no state yet (see scripts/plan.sh).
  empty_state = "backend \"local\" {}\n"
}

# Terragrunt writes this file next to the module before it starts Terraform.
generate "azure" {
  path      = "azure_generated.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    terraform {
    ${get_env("FIRST_PLAN", "false") == "true" ? local.empty_state : local.azure_state}
    }

    provider "azurerm" {
      storage_use_azuread             = true
      resource_provider_registrations = "none"

      features {
        storage {
          data_plane_available = false # the storage account is closed to the internet, also for the pipeline
        }
      }
    }
  EOT
}

# Every part gets these values.
inputs = {
  resource_group_name = local.env.resource_group_name
  location            = local.env.location
  tags                = local.env.tags
}

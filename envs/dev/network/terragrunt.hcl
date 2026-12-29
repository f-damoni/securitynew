# DEV NETWORK
# Only what is special for this part. The rest comes from envs/root.hcl and envs/dev/env.hcl.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../../modules//network"
}

inputs = {
  name          = "vnet-simple-dev"
  address_space = "10.0.0.0/16"
  tags          = { env = "dev", test = "skip" }
}

# This network was first made without Terragrunt, under a different name in the state.
# "moved" tells Terraform it is the same one, so it is not made again. A new folder does not need this.
generate "moved" {
  path      = "moved_generated.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    moved {
      from = module.network.azurerm_virtual_network.this
      to   = azurerm_virtual_network.this
    }
    moved {
      from = module.network.azurerm_subnet.this
      to   = azurerm_subnet.this
    }
  EOT
}

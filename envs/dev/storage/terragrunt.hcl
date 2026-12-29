# DEV STORAGE
# Only what is special for this part. The rest comes from envs/root.hcl and envs/dev/env.hcl.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../../modules//storage-account"
}

inputs = {
  # The code at the end makes the name globally unique, and always the same for this subscription.
  name = "stsimpledev${substr(sha1(get_env("ARM_SUBSCRIPTION_ID", "")), 0, 8)}"
}

# This account was first made without Terragrunt, under a different name in the state.
# "moved" tells Terraform it is the same one, so it is not made again. A new folder does not need this.
generate "moved" {
  path      = "moved_generated.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOT
    moved {
      from = module.storage.azurerm_storage_account.this
      to   = azurerm_storage_account.this
    }
  EOT
}
# test

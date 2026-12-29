# DEV NETWORK, made with Terragrunt
# Only what is special for this part. The rest comes from root.hcl and dev/env.hcl.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

# The same module as the plain Terraform example uses.
terraform {
  source = "../../../modules//network"
}

inputs = {
  name          = "vnet-terragrunt-dev"
  address_space = "10.1.0.0/16"
}

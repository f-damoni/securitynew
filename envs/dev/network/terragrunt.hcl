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
}

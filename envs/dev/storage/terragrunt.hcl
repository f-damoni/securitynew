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

# TEST ONLY: a fake password.
locals {
  admin_password = "fake-password-for-test-3"
}

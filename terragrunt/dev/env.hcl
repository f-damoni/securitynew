# The settings of the dev environment, used by every folder in dev.
# A new environment, for example test: copy the dev folder and change this file.
locals {
  resource_group_name = "rg-simple-storage-dev" # created by scripts/setup.sh
  location            = "northeurope"
  tags                = { env = "dev", managed-by = "terragrunt", owner = "devops", purpose = "demo", cost-center = "demo" }
}

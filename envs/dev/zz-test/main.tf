resource "azurerm_storage_account" "bad" {
  name                       = "bad"
  resource_group_name        = "x"
  location                   = "northeurope"
  account_tier               = "Standard"
  account_replication_type   = "LRS"
  min_tls_version            = "TLS1_0"
  https_traffic_only_enabled = false
}

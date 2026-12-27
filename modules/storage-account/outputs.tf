output "id" {
  description = "Resource ID."
  value       = azurerm_storage_account.this.id
}

output "name" {
  description = "Account name."
  value       = azurerm_storage_account.this.name
}

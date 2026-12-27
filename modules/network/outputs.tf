output "id" {
  description = "Resource ID of the network."
  value       = azurerm_virtual_network.this.id
}

output "subnet_id" {
  description = "Resource ID of the subnet."
  value       = azurerm_subnet.this.id
}

variable "name" {
  description = "Network name."
  type        = string
}

variable "resource_group_name" {
  description = "Existing resource group."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "address_space" {
  description = "IP range of the network, for example 10.0.0.0/16."
  type        = string
}

variable "tags" {
  description = "Tags for the network."
  type        = map(string)
  default     = {}
}

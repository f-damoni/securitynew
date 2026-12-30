# TEST ONLY: a fake password, to see if the security scan finds it. Never do this in real code.
variable "vpn_password" {
  description = "Password of the VPN"
  type        = string
  default     = "fake-password-for-test-1"
}

output "vpn_password" {
  value     = var.vpn_password
  sensitive = true
}

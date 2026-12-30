# Only an example: a fake password, to see if the security scan finds it. Never do this in real code.
# Nothing uses it, so nothing changes in Azure.
# tflint-ignore: terraform_unused_declarations
variable "vpn_password" {
  description = "Password of the VPN"
  type        = string
  default     = "fake-password-for-test"
}

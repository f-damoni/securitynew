# Only an example: a fake password, to see if the security scan finds it. Never do this in real code.
# Nothing uses it, so nothing changes in Azure.
# tflint-ignore: terraform_unused_declarations
variable "db_password" {
  description = "Password of the database"
  type        = string
  default     = "fake-password-for-test"
}

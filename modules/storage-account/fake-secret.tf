# TEST ONLY: one fake password, to see if the secret check finds it. Never do this in real code.
variable "db_password" {
  description = "Password of the database"
  type        = string
  default     = "fake-password-for-test"
}

output "db_password" {
  value     = var.db_password
  sensitive = true
}

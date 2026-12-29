# TEST ONLY: fake passwords, to see if the secret check finds them. Never do this in real code.
variable "db_password" {
  description = "Password of the database"
  type        = string
  default     = "fake-password-for-test-1"
}

locals {
  api_key = "fake-key-for-test-2"
}

output "connection" {
  value     = "${var.db_password}:${local.api_key}"
  sensitive = true
}

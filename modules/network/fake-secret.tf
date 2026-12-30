# Only an example: a fake password, to see if the security scan finds it. Never do this in real code.
# Nothing uses it, so nothing changes in Azure.
locals {
  # tflint-ignore: terraform_unused_declarations
  vpn_address = "Server=vpn.example.com;User=demo;Password=fake-password-for-test;"
}

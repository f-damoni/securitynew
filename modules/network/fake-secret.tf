# Only an example: a fake password, to see if the security scan finds it. Never do this in real code.
# Nothing uses it, so nothing changes in Azure.
locals {
  # tflint-ignore: terraform_unused_declarations
  start_script = <<-EOT
    #!/bin/bash
    export VPN_PASSWORD=fake-password-for-test
  EOT
}

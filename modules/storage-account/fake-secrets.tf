# TEST ONLY: fake secrets, to see if the secret check finds them. Never do this in real code.
locals {
  # 1. An API key in a list of settings
  app_settings = {
    "API_KEY" = "fake-api-key-for-test-1"
  }

  # 2. A password in a start script
  start_script = <<-EOT
    #!/bin/bash
    export DB_PASSWORD=fake-password-for-test-2
  EOT

  # 3. A private key
  private_key = <<-EOT
    -----BEGIN RSA PRIVATE KEY-----
    FAKEKEYFORTESTONLYFAKEKEYFORTESTONLYFAKEKEYFORTESTONLY
    FAKEKEYFORTESTONLYFAKEKEYFORTESTONLYFAKEKEYFORTESTONLY
    -----END RSA PRIVATE KEY-----
  EOT
}

output "fake_secrets" {
  value     = [local.app_settings, local.start_script, local.private_key]
  sensitive = true
}

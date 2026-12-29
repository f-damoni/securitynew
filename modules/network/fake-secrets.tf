# TEST ONLY: fake secrets, to see if the secret check finds them. Never do this in real code.
locals {
  # 1. The password of an app login
  client_secret = "fake-client-secret-1"

  # 2. A database address with the password inside
  database = "Server=demo.example.com;User=admin;Password=fake-password-2;"

  # 3. A storage address with the key inside
  storage = "AccountName=demo;AccountKey=fake-storage-key-3;"
}

output "fake_secrets" {
  value     = [local.client_secret, local.database, local.storage]
  sensitive = true
}

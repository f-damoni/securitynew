# Only an example: a fake key, to see if the security scan finds it. Never do this in real code.
# Nothing uses it, so nothing changes in Azure.
locals {
  # tflint-ignore: terraform_unused_declarations
  storage_address = "AccountName=demo;AccountKey=fake-key-for-test;"
}

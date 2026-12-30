"""Tiny example app. It exists only to show the SBOM: it uses one package, requests."""

import requests

response = requests.get("https://api.github.com/zen", timeout=10)
print(response.text)

# TEST ONLY: a fake password.
db_password = "fake-password-for-test-2"

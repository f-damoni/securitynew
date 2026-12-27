#!/usr/bin/env bash
# Check that the Terraform code is formatted, valid and clean. Any problem fails.
# Needs no Azure login. Run it locally with: bash scripts/lint.sh
set -euo pipefail

IMAGE="ghcr.io/terraform-linters/tflint:v0.66.0@sha256:65b9944a9274c4989492c1d79998c2801664bf8a55fddb4bd3a9e6d73a006ddc"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash

echo "== Format (to fix: terraform fmt -recursive)"
terraform fmt -check -recursive -diff

for folder in envs/*/*/; do
  echo "== Validate $folder"
  terraform -chdir="$folder" init -backend=false -input=false -no-color > /dev/null
  terraform -chdir="$folder" validate -no-color
done

echo "== Lint (TFLint)"
MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/data" -w /data "$IMAGE" --recursive --format=compact
echo "All good."

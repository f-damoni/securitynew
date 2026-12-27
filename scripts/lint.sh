#!/usr/bin/env bash
# Check that the Terraform code is formatted, valid and clean. Any problem fails.
# Needs no Azure login. Runs the same locally and in the pipeline:
#   bash scripts/lint.sh                                    -> check everything
#   bash scripts/lint.sh envs/dev/network modules/network   -> check only these folders
set -euo pipefail

IMAGE="ghcr.io/terraform-linters/tflint:v0.66.0@sha256:65b9944a9274c4989492c1d79998c2801664bf8a55fddb4bd3a9e6d73a006ddc"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash

# No folders given = check all of them.
if [ $# -eq 0 ]; then set -- envs/*/* modules/*; fi

for folder in "$@"; do
  echo "== $folder: format (to fix: terraform fmt -recursive)"
  terraform fmt -check -diff "$folder"

  # Modules are validated through the envs folder that uses them.
  if [[ $folder == envs/* ]]; then
    echo "== $folder: validate"
    terraform -chdir="$folder" init -backend=false -input=false -no-color > /dev/null
    terraform -chdir="$folder" validate -no-color
  fi

  echo "== $folder: lint (TFLint)"
  MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/data" -w "/data/$folder" "$IMAGE" --format=compact
done
echo "All good."

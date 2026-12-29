#!/usr/bin/env bash
# Check that the Terraform code is formatted, valid and clean. Any problem fails.
# Needs no Azure login. Runs the same locally and in the pipeline:
#   bash scripts/lint.sh                                    -> check everything
#   bash scripts/lint.sh envs/dev/network modules/network   -> check only these folders
set -euo pipefail

# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
# shellcheck source=scripts/terragrunt.sh
source "$(dirname "$0")/terragrunt.sh"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash

# No folders given = check all of them.
if [ $# -eq 0 ]; then set -- envs/*/*/ modules/*/; fi

echo "== envs: format (to fix: terragrunt hcl fmt)"
terragrunt hcl fmt --check --diff --working-dir envs

for folder in "$@"; do
  folder=${folder%/}

  # The envs folders have only settings. Validate checks them together with their module.
  if [[ $folder == envs/* ]]; then
    echo "== $folder: validate"
    tg "$folder" init -backend=false -input=false -no-color > /dev/null
    tg "$folder" validate -no-color
    continue
  fi

  echo "== $folder: format (to fix: terraform fmt -recursive)"
  terraform fmt -check -diff "$folder"
  echo "== $folder: lint (TFLint)"
  MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/data" -w "/data/$folder" "$TFLINT_IMAGE" --format=compact
done
echo "All good."

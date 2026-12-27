#!/usr/bin/env bash
# Plan one Terraform folder and write plan.md (the list of changes).
# Usage: bash scripts/plan.sh envs/dev/storage [extra terraform plan options]
set -euo pipefail

folder=$1
shift

terraform -chdir="$folder" init -input=false -no-color \
  -backend-config="storage_account_name=$STATE_ACCOUNT" -backend-config="key=$folder.tfstate"
terraform -chdir="$folder" validate -no-color
terraform -chdir="$folder" plan -input=false -no-color -out=tfplan "$@"

rows=$(terraform -chdir="$folder" show -json tfplan | jq -r '
  .resource_changes[]? | select(.change.actions != ["no-op"] and .change.actions != ["read"])
  | "| \(.change.actions | join(" + ")) | `\(.address)` |"')

{
  echo "## Changes in $folder"
  echo
  if [ -z "$rows" ]; then
    echo "No changes."
  else
    echo "| Action | Resource |"
    echo "|---|---|"
    echo "$rows"
  fi
  echo
  echo "<details><summary>Full plan</summary>"
  echo
  echo '```'
  terraform -chdir="$folder" show -no-color tfplan
  echo '```'
  echo "</details>"
} > plan.md
cat plan.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

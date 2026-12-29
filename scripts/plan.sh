#!/usr/bin/env bash
# Plan one folder and write plan.md (the list of changes).
# Usage: bash scripts/plan.sh envs/dev/storage [extra terraform plan options]
set -euo pipefail

# shellcheck source=scripts/terragrunt.sh
source "$(dirname "$0")/terragrunt.sh"
folder=$1
shift

if ! tg "$folder" init -input=false -no-color 2>&1 | tee init.log; then
  # First run of a new folder: there is no state yet, and the read-only login can't create it.
  # Plan from an empty state instead. The first apply creates the real one.
  grep -q "The specified blob does not exist" init.log || exit 1
  echo "No state yet: planning from an empty one."
  export FIRST_PLAN=true # see envs/root.hcl
  tg "$folder" init -input=false -no-color -reconfigure
fi
tg "$folder" validate -no-color
tg "$folder" plan -input=false -no-color -out=tfplan "$@"

rows=$(tg "$folder" show -json tfplan | jq -r '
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
  tg "$folder" show -no-color tfplan
  echo '```'
  echo "</details>"
} > plan.md
cat plan.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

# Tells the workflow if there is something to apply. Nothing to apply = nobody has to approve.
if [ -n "$rows" ]; then changes=true; else changes=false; fi
echo "changes=$changes" | tee -a "${GITHUB_OUTPUT:-/dev/null}"

# Used by the weekly Azure check: the code did not change, so a difference was made by hand.
if [ "${FAIL_ON_CHANGES:-false}" = true ] && [ -n "$rows" ]; then
  echo "::error title=Azure is different from the code::$folder. See the Summary page for the list."
  exit 1
fi

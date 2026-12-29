#!/usr/bin/env bash
# Run one Terragrunt folder. Used by terragrunt-dev-network.yml.
#   bash scripts/terragrunt.sh lint  terragrunt/dev/network   -> is the code formatted and valid? Needs no Azure login.
#   bash scripts/terragrunt.sh plan  terragrunt/dev/network   -> list of changes (plan.md), changes nothing
#   bash scripts/terragrunt.sh apply terragrunt/dev/network   -> makes the changes of the last plan
set -euo pipefail

action=$1
folder=$2
shift 2
export TG_NON_INTERACTIVE=true TG_NO_COLOR=true TG_TF_FORWARD_STDOUT=true TG_LOG_LEVEL=error
tg() { terragrunt --working-dir "$folder" "$@"; }

case $action in
  lint)
    echo "== format (to fix: terragrunt hcl fmt)"
    terragrunt hcl fmt --check --diff --working-dir terragrunt
    echo "== validate"
    tg init -backend=false -input=false -no-color > /dev/null
    tg validate -no-color
    ;;

  plan)
    if ! tg init -input=false -no-color 2>&1 | tee init.log; then
      # First run of a new folder: there is no state yet, and the read-only login can't create it.
      # Plan from an empty state instead. The first apply creates the real one.
      grep -q "The specified blob does not exist" init.log || exit 1
      echo "No state yet: planning from an empty one."
      export FIRST_PLAN=true
      tg init -input=false -no-color -reconfigure
    fi
    tg plan -input=false -no-color -out=tfplan "$@"

    rows=$(tg show -json tfplan | jq -r '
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
      tg show -no-color tfplan
      echo '```'
      echo "</details>"
    } > plan.md
    cat plan.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
    ;;

  apply)
    tg apply -input=false -no-color tfplan
    ;;

  *)
    echo "Use lint, plan or apply." >&2
    exit 1
    ;;
esac

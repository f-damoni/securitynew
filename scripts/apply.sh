#!/usr/bin/env bash
# Make the changes of the last plan. Run scripts/plan.sh first.
# Usage: bash scripts/apply.sh envs/dev/storage
set -euo pipefail

# shellcheck source=scripts/terragrunt.sh
source "$(dirname "$0")/terragrunt.sh"
tg "$1" apply -input=false -no-color tfplan

#!/usr/bin/env bash
# Check the pipeline itself for mistakes: the workflows (actionlint) and the scripts (ShellCheck).
# Any problem fails. Runs the same locally and in the pipeline: bash scripts/lint-pipeline.sh
set -euo pipefail

# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
export MSYS_NO_PATHCONV=1 # Git Bash: leave /repo alone

echo "== workflows (actionlint)"
docker run --rm -v "$ROOT:/repo" -w /repo "$ACTIONLINT_IMAGE" -color
echo "== scripts (ShellCheck)"
docker run --rm -v "$ROOT:/repo" -w /repo "$SHELLCHECK_IMAGE" -x scripts/*.sh
echo "All good."

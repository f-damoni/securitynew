#!/usr/bin/env bash
# Look for passwords, keys and tokens in the whole repo (tool: Trivy, free). Only warns.
# Shows only the file and line, never the secret itself.
# Writes secrets.md (the list to read) and secrets.sarif (Security tab).
# Runs the same locally and in the pipeline: bash scripts/secrets.sh
set -euo pipefail

# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$TRIVY_IMAGE" "$@"; }

rm -f secrets.json secrets.md secrets.sarif
# trivy-secret.yaml has our own extra rules, for simple passwords.
trivy fs -q --scanners secret --secret-config trivy-secret.yaml \
  --skip-dirs '**/.terraform' --skip-dirs '**/.terragrunt-cache' --skip-dirs '**/node_modules' \
  --format json -o secrets.json .
trivy convert -q --format sarif -o secrets.sarif secrets.json

# The "Where" column: file and line. In the pipeline it links to the code.
code=""
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  code="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/blob/${COMMIT:-$GITHUB_SHA}"
fi
rows=$(jq -r --arg code "$code" '
  [.Results[]? | .Target as $file | .Secrets[]? | . + {file: $file}]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.Severity] // 4)
  | .[] | "\(.file):\(.StartLine)" as $where
  | "| \(.Severity) | \(.Title) | \(if $code == "" then $where else "[\($where)](\($code)/\(.file)#L\(.StartLine))" end) |"' secrets.json | tr -d '\r')

{
  echo "## Secrets in the code"
  echo
  if [ -z "$rows" ]; then
    echo "No secrets found."
  else
    echo "| Severity | What | Where |"
    echo "|---|---|---|"
    echo "$rows"
    echo
    echo "What to do: first make a new password or key, then remove the old one from the code. Only deleting the line is not enough, because Git keeps the old version."
  fi
} > secrets.md
cat secrets.md

# Only warns, like the security check.
serious=$(grep -cE '^\| (HIGH|CRITICAL) ' secrets.md || true)
if [ "$serious" -gt 0 ]; then
  echo "::warning title=Secrets found::$serious HIGH or CRITICAL. See the Summary page."
fi

#!/usr/bin/env bash
# Scan the whole repo with Trivy (free). Writes scan.md (the list) and trivy.sarif (Security tab).
# Runs the same locally and in the pipeline:
#   bash scripts/scan.sh                                    -> list everything
#   bash scripts/scan.sh envs/dev/network modules/network   -> list only these folders
set -euo pipefail

# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$TRIVY_IMAGE" "$@"; }

rm -f trivy.json trivy.sarif scan.md
trivy fs -q --scanners vuln,misconfig,secret --skip-dirs '**/.terraform' --skip-dirs '**/.terragrunt-cache' --format json -o trivy.json .
trivy convert -q --format sarif -o trivy.sarif trivy.json

# Trivy always reads the whole repo; the folders only decide what is listed.
rows=$(jq -r '
  def cell: tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "/");
  [ .Results[]? | .Target as $file
    | select(($ARGS.positional | length) == 0 or any($ARGS.positional[]; . as $dir | $file == $dir or ($file | startswith($dir + "/"))))
    | (.Vulnerabilities[]?   | [.Severity, .VulnerabilityID, "\($file) (\(.PkgName))", .Title // "", "Update to \(.FixedVersion // "n/a")"]),
      (.Misconfigurations[]? | [.Severity, .ID, "\($file):\(.CauseMetadata.StartLine // 1)", .Title, .Resolution // ""]),
      (.Secrets[]?           | [.Severity, .RuleID, "\($file):\(.StartLine)", .Title, "Remove and rotate it"]) ]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.[0]] // 4)
  | .[] | "| " + (map(cell) | join(" | ")) + " |"' trivy.json --args "$@" | tr -d '\r')

{
  echo "## Security findings: ${*:-whole repo}"
  echo
  if [ -z "$rows" ]; then
    echo "No findings."
  else
    echo "| Severity | ID | Where | Problem | Fix |"
    echo "|---|---|---|---|---|"
    echo "$rows"
  fi
} > scan.md
cat scan.md

# HIGH or CRITICAL findings give a yellow warning on the run page. Only the weekly scan fails.
serious=$(grep -cE '^\| (HIGH|CRITICAL) ' scan.md || true)
if [ "$serious" -gt 0 ]; then
  echo "::warning title=Security problems found::$serious HIGH or CRITICAL. Read the list on the Summary page before you approve."
  if [ "${FAIL_ON_SERIOUS:-false}" = true ]; then exit 1; fi
fi

#!/usr/bin/env bash
# Scan with Trivy (free). Writes scan.md (the list) and trivy.sarif (Security tab).
#   bash scripts/scan.sh         -> whole repo
#   bash scripts/scan.sh main    -> only the folders changed since main
set -euo pipefail

IMAGE="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$IMAGE" "$@"; }

rm -rf trivy.json trivy.sarif scan.md .scan
base=${1:-}
target=.
scope="whole repo"

# Copy only the changed folders to .scan and scan that.
# A whole folder, because the .tf files in one folder belong together.
if [ -n "$base" ]; then
  target=.scan
  scope="changed folders only"
  mkdir .scan
  dirs=$(git diff --name-only --diff-filter=d "$base" HEAD | while read -r f; do dirname "$f"; done | sort -u)
  git ls-files | while read -r f; do
    if grep -qxF "$(dirname "$f")" <<< "$dirs"; then cp --parents "$f" .scan/; fi
  done
fi

trivy fs -q --scanners vuln,misconfig,secret --skip-dirs '**/.terraform' --format json -o trivy.json "$target"
trivy convert -q --format sarif -o trivy.sarif trivy.json

rows=$(jq -r '
  def cell: tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "/");
  [ .Results[]? | .Target as $file
    | (.Vulnerabilities[]?   | [.Severity, .VulnerabilityID, "\($file) (\(.PkgName))", .Title // "", "Update to \(.FixedVersion // "n/a")"]),
      (.Misconfigurations[]? | [.Severity, .ID, "\($file):\(.CauseMetadata.StartLine // 1)", .Title, .Resolution // ""]),
      (.Secrets[]?           | [.Severity, .RuleID, "\($file):\(.StartLine)", .Title, "Remove and rotate it"]) ]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.[0]] // 4)
  | .[] | "| " + (map(cell) | join(" | ")) + " |"' trivy.json | tr -d '\r')

{
  echo "## Security findings ($scope)"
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

# Findings don't fail this script. GitHub compares them with main and blocks the merge
# when a pull request adds a NEW HIGH or CRITICAL one (merge rule made by setup.sh).

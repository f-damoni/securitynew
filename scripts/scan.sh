#!/usr/bin/env bash
# Scan the whole repo with Trivy (free). Writes scan.md (the list) and trivy.sarif (Security tab).
# Runs the same locally and in the pipeline: bash scripts/scan.sh
set -euo pipefail

IMAGE="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$IMAGE" "$@"; }

rm -f trivy.json trivy.sarif scan.md
trivy fs -q --scanners vuln,misconfig,secret --skip-dirs '**/.terraform' --format json -o trivy.json .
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
  echo "## Security findings"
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

# Pull request: findings don't fail here. GitHub blocks the merge only for NEW serious ones.
# Before a deploy and in the weekly scan: any HIGH or CRITICAL finding fails.
if [ "${FAIL_ON_SERIOUS:-false}" = true ] && grep -qE '^\| (HIGH|CRITICAL) ' scan.md; then
  echo "FAILED: fix the HIGH and CRITICAL findings."
  exit 1
fi

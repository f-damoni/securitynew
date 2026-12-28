#!/usr/bin/env bash
# Make an SBOM (the list of all packages in an app) and check it for known vulnerabilities.
# Writes sbom.cdx.json (the SBOM, CycloneDX format), sbom.md (the list to read) and sbom.sarif (Security tab).
# Runs the same locally and in the pipeline: bash scripts/sbom.sh apps/demo-app
set -euo pipefail

app=$1
IMAGE="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$IMAGE" "$@"; }

rm -f sbom.cdx.json sbom.json sbom.md sbom.sarif
trivy fs -q --format cyclonedx -o sbom.cdx.json "$app" # 1. make the SBOM
trivy sbom -q --format json -o sbom.json sbom.cdx.json # 2. check the packages in it

# On which line is each package? For example {"requests": 2}
lines=$(grep -nE '^[A-Za-z0-9._-]+==' "$app/requirements.txt" | jq -Rn '
  [inputs | capture("^(?<line>[0-9]+):(?<name>[^=]+)==") | {(.name | ascii_downcase | gsub("[._]"; "-")): (.line | tonumber)}] | add // {}' || true)

# 3. The same result for the Security tab, with the right file and line.
trivy convert -q --format sarif sbom.json | jq --arg app "$app" --argjson lines "$lines" '
  .runs[].results[]? |= (
    ($lines[.message.text | capture("Package: (?<name>[^\\s]+)").name] // 1) as $line
    | .locations[].physicalLocation |= (.artifactLocation.uri |= "\($app)/\(.)" | .region = {startLine: $line}))' > sbom.sarif

# In the pipeline, every package in the lists links to its line in the code.
file=""
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  file="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/blob/${COMMIT:-$GITHUB_SHA}/$app/requirements.txt"
fi
# shellcheck disable=SC2016 # these are jq variables, not bash
link='def link($text; $name): if $file == "" then $text
  else "[\($text)](\($file)\(if $lines[$name] then "#L\($lines[$name])" else "" end))" end;'

packages=$(jq -r --arg file "$file" --argjson lines "$lines" "$link"'
  [.components[]? | select(.purl)] | sort_by(.name)
  | .[] | "| \(link(.name; .name)) | \(.version) |"' sbom.cdx.json | tr -d '\r')
if [ -z "$packages" ]; then
  echo "::error title=Empty SBOM::No packages found in $app. Is there a requirements.txt?"
  exit 1
fi
problems=$(jq -r --arg file "$file" --argjson lines "$lines" "$link"'
  [.Results[]?.Vulnerabilities[]?]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.Severity] // 4)
  | .[] | "| \(.Severity) | \(.VulnerabilityID) | \(link("\(.PkgName) \(.InstalledVersion)"; .PkgName)) | \(.FixedVersion // "no fix yet") |"' sbom.json | tr -d '\r')

{
  echo "## Vulnerabilities in $app"
  echo
  if [ -z "$problems" ]; then
    echo "No known vulnerabilities."
  else
    echo "| Severity | ID | Package | Fixed in |"
    echo "|---|---|---|---|"
    echo "$problems"
  fi
  echo
  echo "## Packages in $app (SBOM)"
  echo
  echo "| Package | Version |"
  echo "|---|---|"
  echo "$packages"
} > sbom.md
cat sbom.md
cat sbom.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

# Only warns, like the security check.
serious=$(grep -cE '^\| (HIGH|CRITICAL) ' sbom.md || true)
if [ "$serious" -gt 0 ]; then
  echo "::warning title=Vulnerable packages found::$serious HIGH or CRITICAL in $app. See the Summary page."
fi

#!/usr/bin/env bash
# Make an SBOM (the list of all packages in an app) and check it for known vulnerabilities.
# Writes sbom.cdx.json (the SBOM, CycloneDX format), sbom.md (the list to read) and sbom.sarif (Security tab).
# Works for Python (requirements.txt) and Node.js (package-lock.json).
# Runs the same locally and in the pipeline: bash scripts/sbom.sh apps/demo-app
set -euo pipefail

app=$1
# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$TRIVY_IMAGE" "$@"; }

# The file with the packages of the app.
if [ -f "$app/package-lock.json" ]; then list=package-lock.json; else list=requirements.txt; fi

rm -f sbom.cdx.json sbom.json sbom.md sbom.sarif
trivy fs -q --format cyclonedx -o sbom.cdx.json "$app" # 1. make the SBOM
trivy sbom -q --format json -o sbom.json sbom.cdx.json # 2. check the packages in it

# On which line is each package? For example {"requests@2.34.2": 2}
if [ "$list" = package-lock.json ]; then
  # Two lines per package:  "node_modules/express": {  and then  "version": "5.3.0",
  lines=$(awk -F'"' '
    $2 ~ /node_modules\// { name = $2; sub(/.*node_modules\//, "", name); line = NR }
    $2 == "version" && name { print name "@" $4, line; name = "" }' "$app/$list")
else
  # One line per package:  requests==2.34.2
  lines=$(awk -F'==' '/^[A-Za-z0-9._-]+==/ { name = tolower($1); gsub(/[._]/, "-", name); print name "@" $2, NR }' "$app/$list" | tr -d '\r')
fi
lines=$(jq -Rn '[inputs | split(" ") | {(.[0]): (.[1] | tonumber)}] | add // {}' <<< "$lines")

# 3. The same result for the Security tab, with the right file and line.
trivy convert -q --format sarif sbom.json | jq --arg app "$app" --argjson lines "$lines" '
  .runs[].results[]? |= (
    ($lines[.message.text | capture("Package: (?<name>[^\\s]+)\\s+Installed Version: (?<version>[^\\s]+)") | "\(.name)@\(.version)"] // 1) as $line
    | .locations[].physicalLocation |= (.artifactLocation.uri |= "\($app)/\(.)" | .region = {startLine: $line}))' > sbom.sarif

# The "Where" column: file and line, for example requirements.txt:7. In the pipeline it links to the code.
file=""
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  file="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/blob/${COMMIT:-$GITHUB_SHA}/$app/$list"
fi
# shellcheck disable=SC2016 # these are jq variables, not bash
where='def where($package): $lines[$package] as $line
  | "\($list)\(if $line then ":\($line)" else "" end)"
  | if $file == "" then . else "[\(.)](\($file)\(if $line then "#L\($line)" else "" end))" end;'

packages=$(jq -r --arg list "$list" --arg file "$file" --argjson lines "$lines" "$where"'
  [.components[]? | select(.purl) | .name = (if .group then "\(.group)/\(.name)" else .name end)] | sort_by(.name)
  | .[] | "| \(.name) | \(.version) | \(where("\(.name)@\(.version)")) |"' sbom.cdx.json | tr -d '\r')
if [ -z "$packages" ]; then
  echo "::error title=Empty SBOM::No packages found in $app. Is there a requirements.txt or package-lock.json?"
  exit 1
fi
problems=$(jq -r --arg list "$list" --arg file "$file" --argjson lines "$lines" "$where"'
  [.Results[]?.Vulnerabilities[]?]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.Severity] // 4)
  | .[] | "| \(.Severity) | \(if .PrimaryURL then "[\(.VulnerabilityID)](\(.PrimaryURL))" else .VulnerabilityID end) | \(.PkgName) \(.InstalledVersion) | \(where("\(.PkgName)@\(.InstalledVersion)")) | \(.FixedVersion // "no fix yet") |"' sbom.json | tr -d '\r')

{
  echo "## Vulnerabilities in $app"
  echo
  if [ -z "$problems" ]; then
    echo "No known vulnerabilities."
  else
    echo "| Severity | ID | Package | Where | Fixed in |"
    echo "|---|---|---|---|---|"
    echo "$problems"
  fi
  echo
  echo "## Packages in $app (SBOM)"
  echo
  echo "| Package | Version | Where |"
  echo "|---|---|---|"
  echo "$packages"
} > sbom.md
cat sbom.md
cat sbom.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

# Only warns, like the security check.
serious=$(grep -cE '^\| (HIGH|CRITICAL) ' sbom.md || true)
if [ "$serious" -gt 0 ]; then
  echo "::warning title=Vulnerable packages found::$serious HIGH or CRITICAL in $app. See the Summary page."
fi

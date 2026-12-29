#!/usr/bin/env bash
# Check a Helm chart. Needs no Kubernetes cluster and deploys nothing.
# Writes helm.md (the lists to read), image.cdx.json (the SBOM of the container image)
# and image.sarif (for the Security tab).
# Runs the same locally and in the pipeline: bash scripts/helm.sh charts/demo-app
set -euo pipefail

chart=$1
HELM="alpine/helm:4.3.3@sha256:7a67b35df96f2ebc295072d4748a82853224c8ea70eed5aaddc107482d0589ba"
TRIVY="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
run() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$@"; }

rm -f helm.md image.cdx.json image.json image.sarif newest.json

echo "== 1. Lint: is the chart correct? A mistake stops here."
run "$HELM" lint "$chart" --strict

echo "== 2. Security: are the settings in the chart safe?"
bash scripts/scan.sh "$chart"

echo "== 3. SBOM: which packages are in the container image, and are they safe?"
image=$(run "$HELM" template demo "$chart" | tr -d '\r' | sed -nE 's/^ *(- )?image: *"?([^" ]+)"?$/\2/p' | sort -u)
if [ "$(wc -w <<< "$image")" -ne 1 ]; then
  echo "::error title=Image not found::Expected one container image in $chart, found: ${image:-none}"
  exit 1
fi
run "$TRIVY" image -q --format cyclonedx -o image.cdx.json "$image"
run "$TRIVY" sbom -q --format json -o image.json image.cdx.json

# The same result for the Security tab. Every problem links to the image line in values.yaml, because that is where you fix it.
line=$(grep -nm1 '^image:' "$chart/values.yaml" | cut -d: -f1 || true)
run "$TRIVY" convert -q --format sarif image.json | jq --arg file "$chart/values.yaml" --argjson line "${line:-1}" '
  .runs[].results[]?.locations = [{physicalLocation: {artifactLocation: {uri: $file}, region: {startLine: $line}}}]' > image.sarif

packages=$(jq '[.components[]? | select(.purl)] | length' image.cdx.json)
problems=$(jq -r '
  [.Results[]?.Vulnerabilities[]?]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.Severity] // 4)
  | .[] | "| \(.Severity) | \(if .PrimaryURL then "[\(.VulnerabilityID)](\(.PrimaryURL))" else .VulnerabilityID end) | \(.PkgName) \(.InstalledVersion) | \(.FixedVersion // "no fix yet") |"' image.json | tr -d '\r')

echo "== 4. Is there a newer version of the image, and is it safer?"
count() { jq '[.Results[]?.Vulnerabilities[]? | select(.Severity == "HIGH" or .Severity == "CRITICAL")] | length' "$1"; }
current="| Current | \`${image%@*}\` | $(count image.json) |"
if ! newest=$(bash scripts/newest-image.sh "$image"); then
  newer="Could not look up the newest version. Try again later."
elif [ "$newest" = "$image" ]; then
  newer="You already use the newest version."
else
  run "$TRIVY" image -q --scanners vuln --format json -o newest.json "$newest"
  newer="| Newest | \`${newest%@*}\` | $(count newest.json) |

To use the newest version, put this line in \`$chart/values.yaml\`:

\`\`\`yaml
image: $newest
\`\`\`"
fi

{
  cat scan.md
  echo
  echo "## Image version"
  echo
  echo "| | Image | HIGH or CRITICAL |"
  echo "|---|---|---|"
  echo "$current"
  if [[ $newer != "|"* ]]; then echo; fi # a sentence needs an empty line after the table
  echo "$newer"
  echo
  echo "## Vulnerabilities in the container image"
  echo
  echo "\`${image%@*}\` has $packages packages."
  echo
  if [ -z "$problems" ]; then
    echo "No known vulnerabilities."
  else
    echo "| Severity | ID | Package | Fixed in |"
    echo "|---|---|---|---|"
    echo "$problems"
  fi
} > helm.md
cat helm.md
cat helm.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

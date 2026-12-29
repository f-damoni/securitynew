#!/usr/bin/env bash
# Check a Helm chart. Needs no Kubernetes cluster and deploys nothing.
# Writes helm.md (the lists to read) and the folder helm-out: one SBOM for every container image,
# and images.sarif (for the Security tab).
# Runs the same locally and in the pipeline: bash scripts/helm.sh charts/demo-app
set -euo pipefail

chart=$1
HELM="alpine/helm:4.3.3@sha256:7a67b35df96f2ebc295072d4748a82853224c8ea70eed5aaddc107482d0589ba"
TRIVY="aquasec/trivy:0.77.0@sha256:6c905f47039ccead7e05e9c452b9a880e02d5a410d7eb6b70fa71fd9f7f54a36"
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
run() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$@"; }
trivy() { run -v trivy-cache:/root/.cache/trivy "$TRIVY" "$@"; } # keeps the list of known problems, so it downloads once

out=helm-out
rm -rf "$out" helm.md
mkdir "$out"

echo "== 1. Lint: is the chart correct? A mistake stops here."
run "$HELM" lint "$chart" --strict

echo "== 2. Security: are the settings in the chart safe?"
bash scripts/scan.sh "$chart"
cp scan.md helm.md

# Counts the HIGH and CRITICAL problems in a Trivy result.
count() { jq '[.Results[]?.Vulnerabilities[]? | select(.Severity == "HIGH" or .Severity == "CRITICAL")] | length' "$1"; }

# Checks one image: SBOM, vulnerabilities and newest version. Adds the result to helm.md.
check_image() {
  local image=$1 file name line key newest newer packages problems
  name=${image%@*} # without the exact code
  file=$out/${name//[^A-Za-z0-9.-]/_} # a safe file name

  trivy image -q --format cyclonedx -o "$file.cdx.json" "$image"
  trivy sbom -q --format json -o "$file.json" "$file.cdx.json"

  # The line of the image in values.yaml, because that is where you fix it.
  line=$(grep -nF -m1 "$image" "$chart/values.yaml" | cut -d: -f1 || true)
  key=$(sed -nE "${line:-1}s/^ *([A-Za-z0-9_-]+):.*/\1/p" "$chart/values.yaml")
  trivy convert -q --format sarif "$file.json" | jq --arg file "$chart/values.yaml" --argjson line "${line:-1}" '
    .runs[].results[]? |= (del(.ruleIndex) | .locations = [{physicalLocation: {artifactLocation: {uri: $file}, region: {startLine: $line}}}])' > "$file.sarif"

  # Is there a newer version, and is it safer?
  if ! newest=$(bash scripts/newest-image.sh "$image"); then
    newer=$'\nCould not look up the newest version. Try again later.'
  elif [ "$newest" = "$image" ]; then
    newer=$'\nYou already use the newest version.'
  else
    trivy image -q --scanners vuln --format json -o "$file.newest.json" "$newest"
    newer="| Newest | \`${newest%@*}\` | $(count "$file.newest.json") |

To use the newest version, put this line in \`$chart/values.yaml\`:

\`\`\`yaml
${key:-image}: $newest
\`\`\`"
  fi

  packages=$(jq '[.components[]? | select(.purl)] | length' "$file.cdx.json")
  problems=$(jq -r '
    [.Results[]?.Vulnerabilities[]?]
    | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.Severity] // 4)
    | .[] | "| \(.Severity) | \(if .PrimaryURL then "[\(.VulnerabilityID)](\(.PrimaryURL))" else .VulnerabilityID end) | \(.PkgName) \(.InstalledVersion) | \(.FixedVersion // "no fix yet") |"' "$file.json" | tr -d '\r')

  {
    echo
    echo "## Image $name"
    echo
    echo "It has $packages packages."
    echo
    echo "| | Image | HIGH or CRITICAL |"
    echo "|---|---|---|"
    echo "| Current | \`$name\` | $(count "$file.json") |"
    echo "$newer"
    echo
    if [ -z "$problems" ]; then
      echo "No known vulnerabilities."
    else
      echo "| Severity | ID | Package | Fixed in |"
      echo "|---|---|---|---|"
      echo "$problems"
    fi
  } >> helm.md
}

echo "== 3. Images: which packages are in them, are they safe, and is there a newer version?"
images=$(run "$HELM" template demo "$chart" | tr -d '\r' | sed -nE 's/^ *(- )?image: *"?([^" ]+)"?$/\2/p' | sort -u)
if [ -z "$images" ]; then
  echo "::error title=No image found::There is no container image in $chart."
  exit 1
fi
for image in $images; do
  echo "-- $image"
  check_image "$image"
done

# One file for the Security tab: the results of all images together.
jq -s '.[0] * {runs: [.[0].runs[0] * {
    results: [.[].runs[].results[]?],
    tool: {driver: {rules: ([.[].runs[].tool.driver.rules[]?] | unique_by(.id))}}
  }]}' "$out"/*.sarif > "$out/images.sarif.tmp"
mv "$out/images.sarif.tmp" "$out/images.sarif"

cat helm.md
cat helm.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

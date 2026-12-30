#!/usr/bin/env bash
# Estimate what one Terraform folder costs per month (tool: Infracost, free plan). Writes cost.md.
# It only informs and changes nothing in Azure.
# Needs infracost and its login in INFRACOST_CLI_AUTHENTICATION_TOKEN. Works on Linux and macOS, not on Windows.
# Usage: bash scripts/cost.sh envs/dev/storage
set -euo pipefail

folder=$1
currency=EUR

# Reads all folders, because the modules are outside of the folder. Only the asked one is listed.
rm -f cost.json cost.md
infracost scan . --json --currency "$currency" > cost.json < /dev/null

{
  echo "## Cost of $folder per month"
  echo
  echo "| Resource | Fixed cost | If it is used a lot (a guess) |"
  echo "|---|---|---|"
  jq -r --arg folder "$folder" --arg currency "$currency" '
    # Adds up one kind of cost, also of the parts inside a resource. 5.1513 becomes 5.15
    def total($kind): [.. | .cost_components? // empty | .[] | .[$kind] // "0" | tonumber] | add // 0;
    def money: . * 100 | round | "\(. / 100 | floor).\(. % 100 | tostring | if length == 1 then "0" + . else . end) \($currency)";
    def row($name): "| \($name) | \(total("base_monthly_cost") | money) | \(total("usage_monthly_cost") | money) |";
    [.projects[] | select(.path == $folder) | .resources[]?] as $all
    | ($all | sort_by(.name)[] | row("`\(.name)`")), ($all | row("**Total**"))' cost.json
  echo
  echo "Fixed cost: you always pay it. The guess: Infracost assumes a lot of data, a small demo costs much less."
} > cost.md
cat cost.md
cat cost.md >> "${GITHUB_STEP_SUMMARY:-/dev/null}"

#!/usr/bin/env bash
# Scan the whole repo with Trivy (free). Writes scan.md (the list) and trivy.sarif (Security tab).
# Runs the same locally and in the pipeline:
#   bash scripts/scan.sh                                    -> list everything
#   bash scripts/scan.sh envs/dev/network modules/network   -> list only these folders
#   bash scripts/scan.sh --other                            -> list only secrets in all other files
set -euo pipefail

# shellcheck source=scripts/tools.sh
source "$(dirname "$0")/tools.sh" # the versions of the tools
ROOT=$(pwd -W 2>/dev/null || pwd) # Windows path in Git Bash
trivy() { MSYS_NO_PATHCONV=1 docker run --rm -v "$ROOT:/repo" -w /repo "$TRIVY_IMAGE" "$@"; }

rm -f trivy.json trivy.sarif scan.md
trivy fs -q --scanners vuln,misconfig,secret --skip-dirs '**/.terraform' --skip-dirs '**/.terragrunt-cache' --format json -o trivy.json .
trivy convert -q --format sarif -o trivy.sarif trivy.json

# In the pipeline, the "Where" column links to the code.
code=""
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  code="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/blob/${COMMIT:-$GITHUB_SHA}"
fi

# Trivy always reads the whole repo. Which files belong in the list?
# shellcheck disable=SC2016 # these are jq variables, not bash
wanted='
  def wanted: . as $file | $ARGS.positional |
    if . == [] then true
    elif . == ["--other"] then $file | test("^(envs/[^/]+/[^/]+|modules/[^/]+|charts/[^/]+)/") | not
    else any(.[]; . as $folder | $file | . == $folder or startswith($folder + "/")) end;'

# The file for the Security tab: only the wanted files too.
jq "$wanted"'.runs[].results |= map(select(.locations[0].physicalLocation.artifactLocation.uri | wanted))' trivy.sarif --args -- "$@" > trivy.sarif.tmp
mv trivy.sarif.tmp trivy.sarif

# The list to read, one line per problem.
rows=$(jq -r --arg code "$code" "$wanted"'
  # File and line, with a link to the code.
  def where($file; $line): "\($file):\($line)" | if $code == "" then . else "[\(.)](\($code)/\($file)#L\($line))" end;
  # Keep the table intact: no line breaks and no "|" in the text.
  def cell: tostring | gsub("[\r\n]+"; " ") | gsub("\\|"; "/");

  [ .Results[]? | .Target as $file | select($file | wanted)
    | if $ARGS.positional == ["--other"] then {Secrets} else . end
    | (.Vulnerabilities[]?   | [.Severity, .VulnerabilityID, "\($file) (\(.PkgName))", .Title // "", "Update to \(.FixedVersion // "n/a")"]),
      (.Misconfigurations[]? | [.Severity, .ID, where($file; .CauseMetadata.StartLine // 1), .Title, .Resolution // ""]),
      (.Secrets[]?           | [.Severity, .RuleID, where($file; .StartLine), .Title, "Make a new one, then remove it from the code"]) ]
  | sort_by({CRITICAL: 0, HIGH: 1, MEDIUM: 2, LOW: 3}[.[0]] // 4)
  | .[] | "| " + (map(cell) | join(" | ")) + " |"' trivy.json --args -- "$@" | tr -d '\r')

case ${1:-} in
  "") title="Security findings: whole repo" ;;
  --other) title="Secrets in the other files" ;;
  *) title="Security findings: $*" ;;
esac
{
  echo "## $title"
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

# HIGH or CRITICAL findings give a yellow warning on the run page. The pipeline also turns the check red (report-findings).
serious=$(grep -cE '^\| (HIGH|CRITICAL) ' scan.md || true)
if [ "$serious" -gt 0 ]; then
  echo "::warning title=Security problems found::$serious HIGH or CRITICAL. Read the list on the Summary page before you approve."
fi

#!/usr/bin/env bash
# Add a grey "Security warning" to a pull request, or to the merge on main,
# if a list has HIGH or CRITICAL problems.
# GitHub has no yellow status, so grey (neutral) is used. It does not block the merge.
# Used by reusable-security.yml, sbom.yml and helm.yml. Needs GH_TOKEN and SHA (the commit to show it on).
# Usage: bash scripts/pr-warning.sh "⚠️ Security warning" scan.md "envs/dev/storage"
set -euo pipefail

name=$1
list=$2
where=$3

serious=$(grep -cE '^\| (HIGH|CRITICAL) ' "$list" || true)
if [ "$serious" -gt 0 ]; then
  gh api "repos/$GITHUB_REPOSITORY/check-runs" --silent \
    -f name="$name" -f head_sha="$SHA" -f status=completed -f conclusion=neutral \
    -f "output[title]=$serious HIGH or CRITICAL in $where" -F "output[summary]=@$list"
fi

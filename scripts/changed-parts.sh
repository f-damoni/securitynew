#!/usr/bin/env bash
# List the parts (envs/*/*) that changed in the last commit, whose module changed,
# or all of them if the shared settings changed (envs/root.hcl, envs/dev/env.hcl).
# Also says if other files or the pipeline itself changed.
# Used by pull-request.yml. Prints for example:
#   parts=[{"name":"storage","environment":"dev","folder":"envs/dev/storage","module":"modules/storage-account"}]
#   other=false
#   pipeline=false
set -euo pipefail

changed=$(git diff --name-only HEAD^1 HEAD)
parts="[]"
for folder in envs/*/*/; do
  folder=${folder%/}
  # The module this folder uses, read from its own settings.
  module=$(grep -ohE 'modules//?[A-Za-z0-9_-]+' "$folder/terragrunt.hcl" | tr -s / | head -n 1)
  for path in "$folder/" "$module/" envs/root.hcl "${folder%/*}/env.hcl"; do
    if grep -q "^$path" <<< "$changed"; then
      parts=$(jq -c --arg folder "$folder" --arg mod "$module" \
        '. + [($folder | split("/")) as $p | {name: $p[2], environment: $p[1], folder: $folder, "module": $mod}]' <<< "$parts")
      break
    fi
  done
done
echo "parts=$parts"

# Anything outside a Terraform part, a module or a chart? (the same list as "--other" in scan.sh)
if grep -qvE '^(envs/[^/]+/[^/]+|modules/[^/]+|charts/[^/]+)/' <<< "$changed"; then echo "other=true"; else echo "other=false"; fi
# A workflow or a script?
if grep -qE '^(\.github|scripts)/' <<< "$changed"; then echo "pipeline=true"; else echo "pipeline=false"; fi

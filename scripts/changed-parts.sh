#!/usr/bin/env bash
# List the parts (envs/*/*) that changed in the last commit, whose module changed,
# or all of them if the shared settings changed (envs/root.hcl, envs/dev/env.hcl).
# Used by pull-request.yml. Prints for example:
#   parts=[{"name":"storage","environment":"dev","folder":"envs/dev/storage","module":"modules/storage-account"}]
set -euo pipefail

changed=$(git diff --name-only HEAD^1 HEAD)
parts="[]"
for folder in envs/*/*/; do
  folder=${folder%/}
  # The module this folder uses, read from its own settings.
  module=$(grep -ohE 'modules//?[A-Za-z0-9_-]+' "$folder/terragrunt.hcl" | tr -s / | head -n 1)
  for path in "$folder/" "$module/" envs/root.hcl "${folder%/*}/env.hcl"; do
    if grep -q "^$path" <<< "$changed"; then
      parts=$(jq -c --arg folder "$folder" --arg module "$module" \
        '. + [($folder | split("/")) as $p | {name: $p[2], environment: $p[1], folder: $folder, module: $module}]' <<< "$parts")
      break
    fi
  done
done
echo "parts=$parts"

#!/usr/bin/env bash
# List the parts (envs/*/*) that changed in the last commit, or whose module changed.
# Used by pull-request.yml. Prints for example:
#   parts=[{"name":"storage","environment":"dev","folder":"envs/dev/storage","module":"modules/storage-account"}]
set -euo pipefail

changed=$(git diff --name-only HEAD^1 HEAD)
parts="[]"
for folder in envs/*/*; do
  # The modules this folder uses, read from its own code.
  modules=$(cat "$folder"/*.tf | grep -oE 'modules/[A-Za-z0-9_-]+' | sort -u | xargs)
  for path in $folder $modules; do
    if grep -q "^$path/" <<< "$changed"; then
      parts=$(jq -c --arg folder "$folder" --arg module "$modules" \
        '. + [($folder | split("/")) as $p | {name: $p[2], environment: $p[1], folder: $folder, module: $module}]' <<< "$parts")
      break
    fi
  done
done
echo "parts=$parts"

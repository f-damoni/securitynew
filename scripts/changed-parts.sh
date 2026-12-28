#!/usr/bin/env bash
# List the parts (envs/*/*) that changed in the last commit, or whose module changed.
# Used by pull-request.yml. Prints for example:
#   PARTS=envs/dev/storage
#   FOLDERS=envs/dev/storage modules/storage-account
set -euo pipefail

changed=$(git diff --name-only HEAD^1 HEAD)
parts=()
folders=()
for part in envs/*/*; do
  # The modules this part uses, read from its own code.
  mapfile -t modules < <(cat "$part"/*.tf | grep -oE 'modules/[A-Za-z0-9_-]+' | sort -u)
  for folder in "$part" "${modules[@]}"; do
    if grep -q "^$folder/" <<< "$changed"; then
      parts+=("$part")
      folders+=("$part" "${modules[@]}")
      break
    fi
  done
done
echo "PARTS=${parts[*]}"
echo "FOLDERS=$(printf '%s\n' "${folders[@]}" | sort -u | xargs)" # each folder once

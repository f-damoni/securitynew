#!/usr/bin/env bash
# Find the newest version of a container image. Prints it with its exact code (digest).
# Compares only versions of the same kind, for example 1.31.5-alpine-slim with 1.31.7-alpine-slim.
# A name without numbers, such as "latest", keeps its name; only the exact code can be newer.
# Usage: bash scripts/newest-image.sh nginxinc/nginx-unprivileged:1.31.5-alpine-slim
set -euo pipefail

image=${1%@*} # without the exact code
CRANE="gcr.io/go-containerregistry/crane@sha256:a7c3de7971100561a150ba68fd3f4beff59555320f7273acaedcfa58fa59a5c7"
crane() { MSYS_NO_PATHCONV=1 docker run --rm "$CRANE" "$@" | tr -d '\r'; }

repo=$image
tag=latest
if [[ ${image##*/} == *:* ]]; then
  repo=${image%:*}
  tag=${image##*:}
fi

if [[ $tag == *[0-9]* ]]; then
  # 1.31.5-alpine-slim becomes the pattern [0-9]+\.[0-9]+\.[0-9]+-alpine-slim
  pattern=$(sed -E 's/\./\\./g; s/[0-9]+/[0-9]+/g' <<< "$tag")
  tags=$(crane ls "$repo")
  tag=$(grep -E "^$pattern\$" <<< "$tags" | sort -V | tail -n 1)
fi
digest=$(crane digest "$repo:$tag")
echo "$repo:$tag@$digest"

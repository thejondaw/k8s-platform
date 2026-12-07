#!/usr/bin/env bash
# npm ci for every app in apps/ - skipped while package-lock.json & mise.lock (Node version) unchanged
set -euo pipefail

for lock in apps/*/package-lock.json; do
  dir="$(dirname "$lock")"
  stamp="${dir}/node_modules/.deps-stamp"
  [ -f "$stamp" ] && [ "$stamp" -nt "$lock" ] && [ "$stamp" -nt mise.lock ] && continue
  echo "npm ci: ${dir}"
  npm ci --prefix "$dir" --no-audit --no-fund --loglevel=error
  mkdir -p "${dir}/node_modules"
  touch "$stamp"
done

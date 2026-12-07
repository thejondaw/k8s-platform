#!/usr/bin/env bash
# SLO specs -> Prometheus rules (Sloth). Spec per service: apps/<name>/slo.yaml
#   generate          -> deploy/charts/checks/rules/slo/<name>.yaml
#   check OUT_DIR     generate into OUT_DIR, fail if committed rules differ (CI)
set -euo pipefail

RULES="deploy/charts/checks/rules/slo"

generate() {
  local out="$1" spec name
  rm -rf "$out"
  mkdir -p "$out"
  for spec in apps/*/slo.yaml; do
    name="$(basename "$(dirname "$spec")")"
    sloth generate --no-log -i "$spec" -o "${out}/${name}.yaml"
  done
}

case "${1:-}" in
  generate) generate "$RULES" ;;
  check)
    generate "$2/slo"
    diff -r "$2/slo" "$RULES" >/dev/null || { echo "SLO rules out of date: mise run slo" >&2; exit 1; }
    ;;
  *) echo "usage: $0 generate|check DIR" >&2; exit 1 ;;
esac

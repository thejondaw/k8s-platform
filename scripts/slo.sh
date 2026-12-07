#!/usr/bin/env bash
# SLO specs -> Prometheus rules (Sloth). Spec per service: apps/<name>/slo.yaml
#   generate          -> deploy/charts/checks/rules/slo/<name>.yaml
#                        + templates/service-slo: rules of the template SLO, ready for new services (Backstage can't run Sloth)
#   check OUT_DIR     generate into OUT_DIR, fail if committed rules differ (CI)
set -euo pipefail

RULES="deploy/charts/checks/rules/slo"
TEMPLATE="templates/service-slo"
# shellcheck disable=SC2016 # Literal Backstage / service:new placeholder
PLACEHOLDER='${{ values.name }}'
SAMPLE="goldenpathsample"        # Sloth rejects "${{": generate with a sample name, swap back

generate() {
  local out="$1" template_out="$2" spec name tmp
  rm -rf "$out" "$template_out"
  mkdir -p "$out" "$template_out"
  for spec in apps/*/slo.yaml; do
    name="$(basename "$(dirname "$spec")")"
    sloth generate --no-log -i "$spec" -o "${out}/${name}.yaml"
  done
  tmp="$(mktemp -d)"
  sed "s/\${{ values\.name }}/${SAMPLE}/g" templates/service/slo.yaml >"${tmp}/slo.yaml"
  sloth generate --no-log -i "${tmp}/slo.yaml" -o "${tmp}/rules.yaml"
  sed "s/${SAMPLE}/\${{ values.name }}/g" "${tmp}/rules.yaml" >"${template_out}/${PLACEHOLDER}.yaml"
  rm -rf "$tmp"
}

case "${1:-}" in
  generate) generate "$RULES" "$TEMPLATE" ;;
  check)
    generate "$2/slo" "$2/service-slo"
    if ! diff -r "$2/slo" "$RULES" >/dev/null || ! diff -r "$2/service-slo" "$TEMPLATE" >/dev/null; then
      echo "SLO rules out of date: mise run slo" >&2
      exit 1
    fi
    ;;
  *) echo "usage: $0 generate|check DIR" >&2; exit 1 ;;
esac

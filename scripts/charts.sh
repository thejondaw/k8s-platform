#!/usr/bin/env bash
# Every chart x values combo that gets deployed
#   lint | render DIR | scan (trivy on RENDERED manifests - raw charts get skipped)
set -euo pipefail

# name | namespace | chart | values files (paths from repo root)
COMBINATIONS=(
  "database-local | dev  | deploy/charts/database | deploy/values/database.yaml deploy/values/local.yaml"
  "database-prod  | prod | deploy/charts/database | deploy/values/database.yaml deploy/values/prod.yaml"
  "checks-local   | dev  | deploy/charts/checks   | "
  "checks-prod    | prod | deploy/charts/checks   | deploy/values/prod.yaml"
  "argocd-prod    | argocd | deploy/argocd        | "
)
# Every service: apps/<name>/values.yaml
for values in apps/*/values.yaml; do
  app="$(basename "$(dirname "$values")")"
  COMBINATIONS+=(
    "${app}-local    | dev  | deploy/charts/app | ${values} deploy/values/local.yaml"
    "${app}-prod     | prod | deploy/charts/app | ${values} deploy/values/prod.yaml"
    "${app}-dev-loop | dev  | deploy/charts/app | ${values} deploy/values/local.yaml deploy/values/dev-loop.yaml"
  )
done

each() {
  local action="$1" out="${2:-}" failed=0 combination name namespace chart files args file output
  for combination in "${COMBINATIONS[@]}"; do
    IFS='|' read -r name namespace chart files <<<"$combination"
    read -r name <<<"$name"; read -r namespace <<<"$namespace"; read -r chart <<<"$chart"
    args=(--namespace "$namespace")
    for file in $files; do args+=(-f "$file"); done
    # Set by Skaffold / Argo CD at deploy
    if [ "$chart" = "deploy/charts/app" ]; then
      args+=(--set image.repository=check --set image.tag=check)
    fi
    if [ "$chart" = "deploy/argocd" ]; then
      args+=(--set repoURL=https://github.com/check/check.git --set images.repository=ghcr.io/check/check)
    fi
    case "$action" in
      lint)
        if output="$(helm lint --strict "$chart" "${args[@]}" 2>&1)"; then
          echo "ok:     ${name}"
        else
          printf 'FAILED: %s\n%s\n' "$name" "$output"
          failed=1
        fi
        ;;
      render)
        helm template "$name" "$chart" "${args[@]}" >"${out}/${name}.yaml"
        ;;
    esac
  done
  return "$failed"
}

case "${1:-}" in
  lint) each lint ;;
  render)
    [ -n "${2:-}" ] || { echo "usage: $0 render DIR" >&2; exit 1; }
    mkdir -p "$2"
    each render "$2"
    ;;
  scan)
    out="$(mktemp -d)"
    trap 'rm -rf "$out"' EXIT
    each render "$out"
    # Built-in checks only - same result locally & CI
    (cd "$out" && trivy config --quiet --skip-check-update --exit-code 1 \
      --ignorefile "${OLDPWD}/.trivyignore.yaml" --config-data "${OLDPWD}/.trivy" .)
    echo "No misconfigurations"
    ;;
  *) echo "usage: $0 lint|render DIR|scan" >&2; exit 1 ;;
esac

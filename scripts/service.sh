#!/usr/bin/env bash
# Golden path: new service from templates/service (docs/golden-path.md)
#   new NAME   apps/NAME: code, Dockerfile, deploy values, Skaffold module, SLO, catalog entry
# Then: mise run deploy (dev). PR + merge -> prod (Argo CD ApplicationSet finds apps/*)
set -euo pipefail

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

new() {
  local name="${1:-}" dir repo
  [[ "$name" =~ ^[a-z][a-z0-9-]{1,28}[a-z0-9]$ ]] || die "usage: mise run service:new NAME (lowercase, digits, -; 3-30 chars)"
  dir="apps/${name}"
  [ ! -e "$dir" ] || die "${dir} exists"
  repo="$(git remote get-url origin | sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##')"

  cp -R templates/service "$dir"
  # __NAME__ name, __VAR__ name for env vars, __REPO__ owner/repo
  find "$dir" -type f -exec sed -i \
    -e "s/__NAME__/${name}/g" -e "s/__VAR__/${name//-/_}/g" -e "s#__REPO__#${repo}#g" {} +
  printf '  - path: %s/skaffold.yaml\n' "$dir" >>skaffold.yaml
  scripts/slo.sh generate

  cat <<MSG
Created ${dir}:
$(cd "$dir" && find . -type f | sort | sed 's#^\./#  #')
Next:
  mise run deploy                  # Build & deploy to dev
  curl -s http://${name}.dev.svc   # From a pod - internal service
  git add ${dir} skaffold.yaml deploy/charts/checks/rules/slo && git commit -m "feat(${name}): Add service"
  PR + merge -> prod (Argo CD finds apps/${name})
MSG
}

case "${1:-}" in
  new) new "${2:-}" ;;
  *) die "usage: $0 new NAME" ;;
esac

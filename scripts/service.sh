#!/usr/bin/env bash
# Golden path: new service = new folder (docs/golden-path.md). Same templates as Backstage "New service"
#   new NAME   templates/service -> apps/NAME, templates/service-slo -> its SLO rules
# Nothing else to edit: CI, Skaffold, Argo CD, tests find services by folder
set -euo pipefail

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# render SRC DEST: Backstage placeholders -> values
render() {
  sed -e "s/\${{ values\.name | replace(\"-\", \"_\") }}/${var}/g" \
    -e "s/\${{ values\.name }}/${name}/g" \
    -e "s#\${{ values\.repo }}#${repo}#g" "$1" >"$2"
}

new() {
  name="${1:-}"
  [[ "$name" =~ ^[a-z][a-z0-9-]{1,28}[a-z0-9]$ ]] || die "usage: mise run service:new NAME (lowercase, digits, -; 3-30 chars)"
  local dir="apps/${name}" file
  [ ! -e "$dir" ] || die "${dir} exists"
  var="${name//-/_}"
  repo="$(git remote get-url origin | sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##')"

  (cd templates/service && find . -type f) | while read -r file; do
    mkdir -p "$(dirname "${dir}/${file}")"
    render "templates/service/${file}" "${dir}/${file}"
  done
  # shellcheck disable=SC2016 # Literal placeholder file name
  render 'templates/service-slo/${{ values.name }}.yaml' "deploy/charts/checks/rules/slo/${name}.yaml"

  cat <<MSG
Created ${dir}:
$(cd "$dir" && find . -type f | sort | sed 's#^\./#  #')
+ deploy/charts/checks/rules/slo/${name}.yaml (SLO alerts)
Next:
  mise run deploy    # Build & deploy to dev
  git add ${dir} deploy/charts/checks/rules/slo/${name}.yaml && git commit -m "feat(${name}): Add service"
  PR + merge -> prod (Argo CD finds apps/${name})
MSG
}

case "${1:-}" in
  new) new "${2:-}" ;;
  *) die "usage: $0 new NAME" ;;
esac

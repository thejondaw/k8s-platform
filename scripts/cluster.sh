#!/usr/bin/env bash
# Cluster lifecycle: up | stop | down | status | ready | prod | prod-remove | backstage | urls
# Prod from another branch: PROD_REVISION=<branch> PROD_IMAGE_TAG=develop mise run prod
# Cluster: CLUSTER_PROVIDER=k3d (default) | kind. Config & overrides: cluster/<provider>/
set -euo pipefail

PROVIDER="${CLUSTER_PROVIDER:-k3d}"
CONFIG="cluster/${PROVIDER}/cluster.yaml"
[ -f "$CONFIG" ] || { echo "ERROR: CLUSTER_PROVIDER=${PROVIDER}: k3d or kind" >&2; exit 1; }
NAME="local-k8s-platform"
REGISTRY="registry.localhost" # Container k3d-registry.localhost, for both providers
REGISTRY_PORT="5001"

# Chart versions
MONITORING_CHART_VERSION="94.4.2" # kube-prometheus-stack
LOKI_CHART_VERSION="7.7.0"
FLUENT_BIT_CHART_VERSION="0.59.0"
TEMPO_CHART_VERSION="3.2.1"
OTEL_OPERATOR_CHART_VERSION="0.130.0"
CNPG_CHART_VERSION="0.29.2"
TRAEFIK_CHART_VERSION="43.1.0"
ARGOCD_CHART_VERSION="10.20.4" # ONLY with prod
BACKSTAGE_CHART_VERSION="2.12.0" # ONLY with mise run backstage

log() { printf '\033[36m==> %s\033[0m\n' "$*"; }
die() { printf '\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

preflight() {
  k3d runtime-info >/dev/null 2>&1 || die "Docker not reachable. Start Docker (mise run doctor)"
}

# --- Provider: create / start / stop / delete. Everything else is the same on any cluster ---

exists() {
  case "$PROVIDER" in
    k3d) k3d cluster list "$NAME" >/dev/null 2>&1 ;;
    kind) grep -qx "$NAME" <<<"$(kind get clusters 2>/dev/null)" ;;
  esac
}

running() {
  case "$PROVIDER" in
    k3d) grep -qE "$NAME +1/1" <<<"$(k3d cluster list "$NAME" 2>/dev/null)" ;;
    kind) [ "$(docker inspect -f '{{.State.Running}}' "${NAME}-control-plane" 2>/dev/null)" = true ] ;;
  esac
}

cluster_create() {
  case "$PROVIDER" in
    k3d) k3d cluster create --config "$CONFIG" ;;
    kind)
      kind create cluster --config "$CONFIG" --wait 180s
      # Registry: same image names as k3d (localhost:5001/...) -> registry container on kind network
      docker network connect kind "k3d-${REGISTRY}" 2>/dev/null || true
      for host in "localhost:${REGISTRY_PORT}" "127.0.0.1:${REGISTRY_PORT}"; do
        docker exec "${NAME}-control-plane" sh -c "mkdir -p '/etc/containerd/certs.d/${host}' &&
          printf '[host.\"http://k3d-${REGISTRY}:5000\"]\n' >'/etc/containerd/certs.d/${host}/hosts.toml'"
      done
      ;;
  esac
}

cluster_start() {
  case "$PROVIDER" in
    k3d) k3d cluster start "$NAME" ;;
    kind) docker start "${NAME}-control-plane" >/dev/null ;;
  esac
}

cluster_stop() {
  case "$PROVIDER" in
    k3d) k3d cluster stop "$NAME" ;;
    kind) docker stop "${NAME}-control-plane" >/dev/null ;;
  esac
}

cluster_delete() {
  case "$PROVIDER" in
    k3d) k3d cluster delete --config "$CONFIG" ;;
    kind) kind delete cluster --name "$NAME" ;;
  esac
}

# Values: cluster/platform/<name>.yaml + cluster/<provider>/<name>.yaml if any
values() {
  echo "cluster/platform/$1.yaml"
  [ ! -f "cluster/${PROVIDER}/$1.yaml" ] || echo "cluster/${PROVIDER}/$1.yaml"
}

ensure_registry() {
  k3d registry list "k3d-${REGISTRY}" >/dev/null 2>&1 && return
  log "Creating registry localhost:${REGISTRY_PORT}"
  k3d registry create "$REGISTRY" --port "127.0.0.1:${REGISTRY_PORT}" >/dev/null
}

wait_ready() {
  log "Waiting for node"
  kubectl wait node --all --for=condition=Ready --timeout=180s >/dev/null
  # Cluster from before own Traefik: built-in one holds port 80
  if kubectl -n kube-system get deployment traefik >/dev/null 2>&1; then
    die "Cluster has k3s built-in Traefik (older version). Recreate: mise run down && mise run up"
  fi
}

# install_release <release> <namespace> <chart> <repo> <version> <values>...
# Skipped if chart & values unchanged - no-op upgrade still takes ~50 s
install_release() {
  local release="$1" namespace="$2" chart="$3" repo="$4" version="$5" config file args=()
  shift 5
  for file in "$@"; do args+=(--values "$file"); done
  config="$( (echo "$chart $version"; cat "$@") | sha256sum | cut -c1-16)"
  if [ -n "$(helm list --namespace "$namespace" --selector "name=${release},status=deployed,config=${config}" -q)" ]; then
    log "  ${release}: up to date"
    return
  fi
  helm upgrade --install "$release" "$chart" --repo "$repo" --version "$version" \
    --namespace "$namespace" --create-namespace "${args[@]}" \
    --labels "config=${config}" --wait --timeout 10m >/dev/null
}

install_platform() {
  local traefik_values
  mapfile -t traefik_values < <(values traefik)
  log "Installing ingress"
  install_release traefik traefik traefik https://traefik.github.io/charts \
    "$TRAEFIK_CHART_VERSION" "${traefik_values[@]}"
  # Monitoring FIRST - others need its CRDs
  log "Installing monitoring"
  install_release monitoring monitoring kube-prometheus-stack https://prometheus-community.github.io/helm-charts \
    "$MONITORING_CHART_VERSION" cluster/platform/kube-prometheus-stack.yaml
  log "Installing logs"
  install_release loki monitoring loki https://grafana.github.io/helm-charts \
    "$LOKI_CHART_VERSION" cluster/platform/loki.yaml
  install_release fluent-bit monitoring fluent-bit https://fluent.github.io/helm-charts \
    "$FLUENT_BIT_CHART_VERSION" cluster/platform/fluent-bit.yaml
  log "Installing tracing"
  install_release tempo monitoring tempo https://grafana-community.github.io/helm-charts \
    "$TEMPO_CHART_VERSION" cluster/platform/tempo.yaml
  install_release otel-operator monitoring opentelemetry-operator https://open-telemetry.github.io/opentelemetry-helm-charts \
    "$OTEL_OPERATOR_CHART_VERSION" cluster/platform/opentelemetry-operator.yaml
  # Operator webhook answers a few seconds AFTER its pod is Ready - retry
  for attempt in $(seq 1 30); do
    kubectl apply --server-side --field-manager=local-k8s-platform -f cluster/platform/tracing.yaml >/dev/null 2>&1 && break
    [ "$attempt" -lt 30 ] || die "OpenTelemetry Operator webhook not answering"
    sleep 2
  done
  log "Installing CloudNativePG"
  install_release cnpg cnpg-system cloudnative-pg https://cloudnative-pg.github.io/charts \
    "$CNPG_CHART_VERSION" cluster/platform/cloudnative-pg.yaml
}

github_repository() {
  git remote get-url origin | sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##'
}

# Argo CD + root app. Root app renders deploy/argocd from Git = list of prod apps
install_prod() {
  local repository revision="${PROD_REVISION:-main}" image_tag="${PROD_IMAGE_TAG:-}"
  repository="$(github_repository)"
  log "Installing Argo CD"
  install_release argocd argocd argo-cd https://argoproj.github.io/argo-helm \
    "$ARGOCD_CHART_VERSION" cluster/platform/argo-cd.yaml
  scripts/telegram.sh apply
  log "Prod follows ${revision}"
  kubectl apply --server-side --field-manager=local-k8s-platform -f - >/dev/null <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: prod
  namespace: argocd
  labels:
    app.kubernetes.io/part-of: local-k8s-platform
  finalizers:
    - resources-finalizer.argocd.argoproj.io/foreground
spec:
  project: default
  source:
    repoURL: https://github.com/${repository}.git
    targetRevision: ${revision}
    path: deploy/argocd
    helm:
      parameters:
        - name: repoURL
          value: https://github.com/${repository}.git
        - name: targetRevision
          value: ${revision}
        - name: images.repository
          value: ghcr.io/${repository,,}
$([ -z "$image_tag" ] || printf '        - name: images.tag\n          value: "%s"\n' "$image_tag")
  destination:
    server: https://kubernetes.default.svc
    namespace: argocd
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
EOF
}

# Developer portal. Catalog from GitHub: catalog-info.yaml on BACKSTAGE_BRANCH (default main)
# BACKSTAGE_GITHUB_TOKEN (optional): "New service" opens PRs, catalog without rate limit
install_backstage() {
  local repository branch="${BACKSTAGE_BRANCH:-main}"
  repository="$(github_repository)"
  log "Installing Backstage (catalog: ${repository}@${branch})"
  kubectl apply --server-side --field-manager=local-k8s-platform -f cluster/platform/backstage-db.yaml >/dev/null
  kubectl -n backstage create configmap backstage-env --dry-run=client -o yaml \
    --from-literal=CATALOG_REPO="$repository" --from-literal=CATALOG_BRANCH="$branch" | kubectl apply -f - >/dev/null
  if [ -n "${BACKSTAGE_GITHUB_TOKEN:-}" ]; then # Token via stdin - never in process list
    printf '%s' "$BACKSTAGE_GITHUB_TOKEN" | kubectl -n backstage create secret generic backstage-github \
      --from-file=token=/dev/stdin --dry-run=client -o yaml | kubectl apply -f - >/dev/null
    log "  GitHub token: set"
  elif ! kubectl -n backstage get secret backstage-github >/dev/null 2>&1; then
    log "  GitHub token: none - catalog works, New service can't open PRs"
  fi
  log "  Waiting for its PostgreSQL"
  kubectl -n backstage wait cluster.postgresql.cnpg.io/backstage-db --for=condition=Ready --timeout=300s >/dev/null
  install_release backstage backstage backstage https://backstage.github.io/charts \
    "$BACKSTAGE_CHART_VERSION" cluster/platform/backstage.yaml
  # Env (branch, token) read at start only
  kubectl -n backstage rollout restart deployment/backstage >/dev/null
  kubectl -n backstage rollout status deployment/backstage --timeout=300s >/dev/null
}

print_urls() {
  local password
  password="$(kubectl -n monitoring get secret monitoring-grafana -o jsonpath='{.data.admin-password}' | base64 -d)"
  printf 'Grafana       http://grafana.localhost:8080       admin / %s\n' "$password"
  printf 'Prometheus    http://prometheus.localhost:8080\n'
  printf 'Alertmanager  http://alertmanager.localhost:8080\n'
  printf 'Dev           http://web.localhost:8080\n'
  if password="$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null)"; then
    printf 'Argo CD       http://argocd.localhost:8080        admin / %s\n' "$(base64 -d <<<"$password")"
    printf 'Prod          http://web.prod.localhost:8080\n'
  fi
  if kubectl -n backstage get deployment backstage >/dev/null 2>&1; then
    printf 'Backstage     http://backstage.localhost:8080     Enter as guest\n'
  fi
}

case "${1:-}" in
  up)
    preflight
    ensure_registry
    if exists; then
      log "Starting cluster (${PROVIDER})"
      cluster_start
    else
      log "Creating cluster (${PROVIDER})"
      cluster_create
    fi
    wait_ready
    install_platform
    kubectl config set-context --current --namespace=dev >/dev/null
    log "Ready"
    print_urls
    ;;
  stop)
    preflight
    exists || die "No cluster"
    cluster_stop
    ;;
  down)
    preflight
    # Registry FIRST - it blocks deletion of cluster network
    if k3d registry list "k3d-${REGISTRY}" >/dev/null 2>&1; then
      k3d registry delete "k3d-${REGISTRY}"
    fi
    if exists; then
      cluster_delete
    else
      log "No cluster"
    fi
    ;;
  ready)
    preflight
    exists || die "No cluster - mise run up"
    running || die "Cluster stopped - mise run up"
    # readyReplicas, NOT Available: scaled to 0 is "Available" too
    for _ in $(seq 1 30); do
      ready="$(kubectl -n cnpg-system get deployment cnpg-cloudnative-pg -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
      [ "${ready:-0}" -ge 1 ] && exit 0
      sleep 2
    done
    die "CloudNativePG not ready - mise run up"
    ;;
  prod)
    install_prod
    log "Ready. First prod sync ~2 min"
    print_urls
    ;;
  backstage)
    install_backstage
    log "Ready"
    print_urls
    ;;
  prod-remove)
    preflight
    exists || die "No cluster"
    kubectl -n argocd delete application prod --ignore-not-found --wait=true --timeout=5m
    scripts/telegram.sh remove
    log "Prod removed, Argo CD stays"
    ;;
  urls)
    preflight
    exists || die "No cluster - mise run up"
    print_urls
    ;;
  status)
    preflight
    exists || { log "No ${PROVIDER} cluster"; exit 0; }
    kubectl get nodes -o wide
    kubectl get pods -n kube-system
    ;;
  *)
    die "usage: $0 up|stop|down|status|ready|prod|prod-remove|backstage|urls"
    ;;
esac

#!/usr/bin/env bash
# Environment check. Exit 1 = something BLOCKS the cluster
set -uo pipefail

MIN_RAM_GB=8 # Cluster + metrics, logs, traces ~3 GB, prod +1 GB, builds
REC_RAM_GB=16
MAX_SWAP_USED_MB=256
MIN_DISK_FREE_GB=15 # Volumes: metrics 10, traces 5, logs 2 GB + images
REC_DISK_FREE_GB=30
MAX_DISK_USED_PCT=85 # Kubernetes evicts pods at ~90%
MIN_WMEM_DEFAULT=4194304 # Rootless Docker: NetworkPolicy rules must fit one netlink send
CLUSTER="local-k8s-platform"
REGISTRY="k3d-registry.localhost"

failed=0

ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
fail() { printf '  \033[31m✘\033[0m %s\n' "$*"; failed=1; }
hint() { printf '      %s\n' "$@"; }

macos=0
[ "$(uname -s)" = Darwin ] && macos=1

echo "Tools"
missing="$(mise ls --current --missing 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
if [ -n "$missing" ]; then
  fail "Not installed: $missing"
  hint "mise install"
else
  ok "All tools installed"
fi

echo "Docker"
if k3d runtime-info >/dev/null 2>&1; then
  ok "Reachable"
  docker buildx version >/dev/null 2>&1 || warn "No buildx - legacy builder, slower"
  # Rootless: k3s can't raise its socket buffer -> iptables-restore "Message too large",
  # NetworkPolicies SILENTLY stop applying to new pods once rules outgrow the default buffer
  wmem="$(cat /proc/sys/net/core/wmem_default 2>/dev/null || echo 0)"
  if grep -q rootless <<<"$(docker info --format '{{.SecurityOptions}}' 2>/dev/null)" && [ "$wmem" -lt "$MIN_WMEM_DEFAULT" ]; then
    warn "Rootless Docker + net.core.wmem_default=${wmem} - NetworkPolicies break as pods grow"
    hint "NixOS: boot.kernel.sysctl.\"net.core.wmem_default\" = ${MIN_WMEM_DEFAULT};" \
      "Other: echo net.core.wmem_default=${MIN_WMEM_DEFAULT} | sudo tee /etc/sysctl.d/90-k3s.conf && sudo sysctl --system"
  fi
  # kind mounts /lib/modules into its node
  if [ "${CLUSTER_PROVIDER:-k3d}" = kind ] && [ ! -d /lib/modules ]; then
    fail "CLUSTER_PROVIDER=kind needs /lib/modules - none here (NixOS). Use k3d (default)"
  fi
elif [ -S /var/run/docker.sock ] && [ ! -w /var/run/docker.sock ]; then
  fail "No access to /var/run/docker.sock"
  if grep -qw docker <<<"$(id -nG)"; then
    hint "In docker group - service running? sudo systemctl start docker"
  else
    hint "sudo usermod -aG docker \$USER, then log out & in"
  fi
elif [ -S /var/run/docker.sock ]; then
  fail "Docker not answering"
  hint "sudo systemctl start docker"
else
  if command -v docker >/dev/null; then fail "Docker CLI only, NO daemon"; else fail "Docker not installed"; fi
  hint "NixOS: virtualisation.docker.enable = true; + docker group" "Other: https://docs.docker.com/engine/install/"
fi

echo "Resources"
if [ "$macos" = 1 ]; then
  ram_mb=$(( $(sysctl -n hw.memsize) / 1024 / 1024 ))
else
  ram_mb=$(( $(awk '/^MemTotal:/ {print $2}' /proc/meminfo) / 1024 ))
fi
ram="$(awk -v mb="$ram_mb" 'BEGIN {printf "%.1f GB", mb / 1024}')"
if [ "$ram_mb" -lt $(( MIN_RAM_GB * 1024 - 512 )) ]; then
  fail "RAM ${ram} - need ${MIN_RAM_GB} GB"
elif [ "$ram_mb" -lt $(( REC_RAM_GB * 1024 - 512 )) ]; then
  warn "RAM ${ram} - tight, ${REC_RAM_GB} GB recommended"
else
  ok "RAM ${ram}"
fi

# Swap used = memory ran out: Kubernetes stalls, pods restart
if [ "$macos" = 0 ]; then
  swap_used_mb="$(awk '/^SwapTotal:/ {t=$2} /^SwapFree:/ {f=$2} END {print int((t - f) / 1024)}' /proc/meminfo)"
  [ "$swap_used_mb" -ge "$MAX_SWAP_USED_MB" ] && warn "Swap in use: ${swap_used_mb} MB - memory ran out"
fi

disk_path="/"
[ -d /var/lib/docker ] && disk_path=/var/lib/docker
free_gb=$(( $(df -Pk "$disk_path" | awk 'NR==2 {print $4}') / 1024 / 1024 ))
used_pct=$(df -Pk "$disk_path" | awk 'NR==2 {gsub("%",""); print $5}')
if [ "$free_gb" -lt "$MIN_DISK_FREE_GB" ] || [ "$used_pct" -ge "$MAX_DISK_USED_PCT" ]; then
  fail "Disk ${disk_path}: ${free_gb} GB free, ${used_pct}% used"
  hint "docker system prune"
elif [ "$free_gb" -lt "$REC_DISK_FREE_GB" ]; then
  warn "Disk ${disk_path}: ${free_gb} GB free - ${REC_DISK_FREE_GB} GB recommended"
else
  ok "Disk ${disk_path}: ${free_gb} GB free"
fi

echo "Ports"
cluster_running=0
grep -qE "$CLUSTER +1/1" <<<"$(k3d cluster list "$CLUSTER" 2>/dev/null)" && cluster_running=1
[ "$(docker inspect -f '{{.State.Running}}' "${CLUSTER}-control-plane" 2>/dev/null)" = true ] && cluster_running=1 # kind
registry_running=0 # Registry keeps running after stop - its port is ours
grep -q running <<<"$(k3d registry list "$REGISTRY" 2>/dev/null)" && registry_running=1
for entry in "8080:ingress:$cluster_running" "6550:Kubernetes API:$cluster_running" "5001:registry:$registry_running"; do
  IFS=: read -r port purpose ours <<<"$entry"
  if ! (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null; then
    ok "${port} ${purpose} free"
  elif [ "$ours" = 1 ]; then
    ok "${port} ${purpose} - ours"
  else
    fail "${port} ${purpose} TAKEN by another program"
    hint "ss -ltnp 'sport = :${port}'"
  fi
done

echo "Cluster"
if [ "$cluster_running" = 1 ]; then
  ok "Running"
  ready="$(kubectl -n cnpg-system get deployment cnpg-cloudnative-pg -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
  if [ "${ready:-0}" -ge 1 ]; then
    ok "CloudNativePG ready"
  else
    fail "CloudNativePG not ready"
    hint "Just started? Wait a minute. Else: mise run up"
  fi
else
  warn "Not running - mise run up"
fi

echo
if [ "$failed" = 1 ]; then
  printf '\033[31mFix failed checks first.\033[0m\n'
  exit 1
fi
printf '\033[32mAll good.\033[0m\n'

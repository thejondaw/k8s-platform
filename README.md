# local-k8s-platform

[![CI](https://github.com/thejondaw/local-k8s-platform/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/thejondaw/local-k8s-platform/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/thejondaw/local-k8s-platform)](https://github.com/thejondaw/local-k8s-platform/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**Incident training ground on Kubernetes.** Production-grade platform + apps buggy BY DESIGN.
Break things, get paged, follow the runbook, find the cause in metrics -> logs -> traces. **$0, runs on a laptop.**

## Why

| | |
|---|---|
| **Problem** | On-call engineers learn on real incidents. Shared staging is expensive, breaking it for practice blocks other teams. Incidents take hours: people don't know where to look |
| **Solution** | Laptop copy of the production platform - same images, charts, GitOps, alerts & SLOs as `prod`, only values differ. Services have known bugs **ON PURPOSE**, code NOT fixed - platform DETECTS them |
| **Drill** | Inject a failure, get the real alert, follow the runbook, prove the root cause with data |
| **Measure** | Time to first action, time to root cause, MTTR per drill |

## Drill: database outage

```sh
mise run scenario:db-outage   # DB down 3 min, then back
```

1. **Detect** - `APINotAnswering`, `WebPageBroken` fire. In `prod`: Telegram message with runbook link
2. **Assess** - Grafana -> **SLO / Detail**: journey error budget burning, how fast
3. **Diagnose** - runbook [api-not-answering](docs/runbooks/api-not-answering.md):
   trace shows API request hanging 5 s, logs show `Error acquiring client`, DB pods gone
4. **Root cause** - known bug `api-no-response`: on a DB error the API never answers, so one DB blip = page hangs for every visitor
5. **Recover** - DB back, page works. Script prints how long the visitor waited

Other drills: `mise run scenario:load` (DB connection per request -> latency & CPU). Bugs list: [Known bugs](#known-bugs).

## Inside

| | |
|---|---|
| GitOps | Argo CD app-of-apps, `main` = prod. Releases from Conventional Commits |
| Reliability | 4 SLOs, multi-window burn-rate alerts, error budget policy, runbook per alert |
| Observability | Metrics, logs, traces (OpenTelemetry, no app code changes) - linked in Grafana |
| Database | PostgreSQL by CloudNativePG: replicas, failover, generated passwords |
| Security | NetworkPolicies, non-root read-only containers, signed images + SBOM, SOPS-encrypted secrets, CVE scans |
| CI | Same `mise` tasks as laptop: lint, tests, image build & scan, e2e in k3d AND kind, publish |
| Golden path | `mise run service:new NAME` -> service with CI, deploy, SLO, alerts, traces. Found by folder: [docs/golden-path.md](docs/golden-path.md) |
| Developer portal | Backstage: service catalog, Kubernetes view, **New service** form -> PR. [docs/backstage.md](docs/backstage.md) |
| Host setup | Ansible playbook, one command |

## Start

Linux, 8 GB RAM & 15 GB disk min (16 / 30 recommended). Needs `git` & `curl` - most systems have them.

### Ubuntu / Debian / Fedora / Arch

```sh
curl https://mise.run | sh
git clone https://github.com/thejondaw/local-k8s-platform.git
cd local-k8s-platform
~/.local/bin/mise trust
~/.local/bin/mise run bootstrap   # Ansible: Docker, docker group, mise in shell. Asks sudo password
```

[`ansible/bootstrap.yml`](ansible/bootstrap.yml) - idempotent, rerun = only checks. Docker already installed = kept.

### NixOS

Add to `/etc/nixos/configuration.nix` (`<you>` = your user), then `sudo nixos-rebuild switch`:

```nix
virtualisation.docker.enable = true;
users.users.<you>.extraGroups = [ "docker" ];
programs.nix-ld.enable = true; # mise downloads prebuilt binaries
environment.systemPackages = with pkgs; [ git curl ];
```

```sh
curl https://mise.run | sh
echo 'eval "$(~/.local/bin/mise activate bash)"' >> ~/.bashrc  # fish: echo '~/.local/bin/mise activate fish | source' >> ~/.config/fish/config.fish
git clone https://github.com/thejondaw/local-k8s-platform.git
cd local-k8s-platform && ~/.local/bin/mise trust
```

### Run

**Log out & back in** first - docker group & mise apply only to NEW sessions.

```sh
cd local-k8s-platform   # Installs everything else (~2 min first time)
mise run doctor         # Check: all green?
mise run up             # Cluster + platform
mise run deploy         # Apps -> namespace dev
mise run prod           # Argo CD + prod from main. Prints all URLs
```

## Commands

All: `mise tasks`

| `mise run ...` | What |
|---|---|
| `bootstrap` | Host setup: Docker, mise in shell (Ansible) |
| `up` / `stop` / `down` | Cluster: create / pause / DELETE. k3d by default, `CLUSTER_PROVIDER=kind` - kind |
| `dev` | Dev loop (file sync) |
| `deploy` / `e2e` | Prod-like deploy to `dev` / end-to-end checks |
| `urls` | Addresses & passwords |
| `scenario:db-outage` / `scenario:load` | Reproduce bugs, watch Grafana |
| `service:new NAME` | New service from template: [golden path](docs/golden-path.md) |
| `slo` | SLO specs -> Prometheus rules |
| `prod` / `prod:remove` | Argo CD + namespace `prod` from `main` |
| `backstage` | Developer portal (OPTIONAL, ~1 GB RAM) |
| `telegram` / `telegram:test` | Set up Telegram alerts / test alert |
| `lint` / `test` / `report` | Same as CI |
| `release:preview` / `release` | Next version / PR `develop` -> `main` |

## URLs

| | |
|---|---|
| App dev | http://web.localhost:8080 |
| App prod | http://web.prod.localhost:8080 |
| Grafana | http://grafana.localhost:8080 - home: cluster. **Drilldown -> Logs / Traces**. SLOs: **High level Sloth SLOs** |
| Prometheus | http://prometheus.localhost:8080 |
| Alertmanager | http://alertmanager.localhost:8080 |
| Argo CD | http://argocd.localhost:8080 |
| Backstage | http://backstage.localhost:8080 - enter as guest |

Listens on 127.0.0.1 ONLY - apps are vulnerable.
Other machine: `ssh -N -L 8081:localhost:8080 host`, then http://web.localhost:8081

## Map

```
ansible/              Host setup playbook (mise run bootstrap)
apps/<name>/          Service = folder: code, Dockerfile, values, Skaffold module, SLO, catalog entry
templates/
  service/            Golden path template (mise run service:new, Backstage)
  service-slo/        Its SLO rules (generated, mise run slo)
  backstage/          Backstage Software Template "New service"
catalog-info.yaml     Backstage catalog root: system, team, database
cluster/
  k3d/, kind/         Cluster per provider (CLUSTER_PROVIDER): node, registry, ingress port
  platform/           Platform Helm values: monitoring, logs, tracing, PostgreSQL operator, Argo CD, Backstage
  telegram/           Alert route + ENCRYPTED bot token
deploy/
  charts/app/         Chart for every service
  charts/database/    PostgreSQL cluster
  charts/checks/      Synthetic checks, alert rules, generated SLO rules, Known bugs dashboard
  values/             Per env (local.yaml, prod.yaml) & database
  argocd/             Prod: app-of-apps + ApplicationSet over apps/*
  skaffold.yaml       Database & checks for dev
docs/                 SLOs & error budget policy, golden path, runbook per alert
scripts/              What mise tasks run
.github/              CI, branch rules, release notes template
.mise.toml            Tools (PINNED) & tasks
lefthook.yml          Git hooks
```

## Tools

| Tool | Role | Driven by |
|---|---|---|
| mise | Installs pinned tools, runs tasks | `.mise.toml`, `mise.lock` |
| Ansible | Host setup: Docker, docker group, mise in shell | `ansible/bootstrap.yml` |
| Docker | Runs cluster, builds images | System service |
| k3d | Kubernetes (k3s) in Docker + image registry. Default | `cluster/k3d/` |
| kind | Same platform on upstream Kubernetes in Docker: `CLUSTER_PROVIDER=kind`. CI runs E2E on both | `cluster/kind/` |
| Traefik | Ingress `*.localhost:8080`, starts every trace | `cluster/platform/traefik.yaml` |
| Helm | Installs platform & apps | `scripts/cluster.sh`, Skaffold, Argo CD |
| Skaffold | Build -> registry -> deploy to `dev` | `apps/*/skaffold.yaml`, `deploy/skaffold.yaml` (`scripts/skaffold.sh` joins them) |
| CloudNativePG | PostgreSQL: replicas, failover, passwords | `deploy/charts/database` |
| Prometheus | Metrics & alert rules | `cluster/platform/kube-prometheus-stack.yaml`, `deploy/charts/checks/rules` |
| Blackbox exporter | Synthetic checks - calls pages like a user | `deploy/charts/checks/values.yaml` |
| Grafana | Dashboards (grafana.com presets + Known bugs) & logs | `cluster/platform/kube-prometheus-stack.yaml` |
| Loki + Fluent Bit | Logs: collect, store, alert | `cluster/platform/loki.yaml`, `fluent-bit.yaml` |
| OpenTelemetry Operator | Injects tracing into Node.js pods - app code UNCHANGED. Runs Collector | `cluster/platform/tracing.yaml` |
| Tempo | Traces: store, service graph & RED metrics -> Prometheus | `cluster/platform/tempo.yaml` |
| Alertmanager | Alerts -> Telegram (prod, critical) + runbook link | `cluster/telegram` |
| Sloth | SLO spec -> recording rules & burn-rate alerts | `apps/*/slo.yaml`, [docs/slo.md](docs/slo.md) |
| Argo CD | GitOps: `prod` = branch `main`. ApplicationSet: one app per `apps/*` | `deploy/argocd` |
| Backstage | Developer portal: catalog, Kubernetes tab, Software Template | `catalog-info.yaml`, `cluster/platform/backstage.yaml` |
| SOPS + age | Secrets ENCRYPTED in Git | `.sops.yaml`, key `~/.config/sops/age/keys.txt` |
| lefthook | Lint before commit | `lefthook.yml` |
| GitHub Actions | CI: lint, tests, images, E2E, release | `.github/workflows/ci.yml` |
| Trivy, gitleaks, hadolint, shellcheck, yamllint, actionlint, zizmor | Linters & scanners | `mise run lint` |
| cosign, crane | Sign & push images to GHCR | CI |
| cocogitto | Version from commits, release notes | `cog.toml` |

## Observability

One visitor request, three signals - linked in Grafana:

```
Traefik ──> web ──> api ──> PostgreSQL        one trace (Tempo), spans per hop & per DB call
   │         │       │
metrics   logs    logs                         exemplar dot -> trace, span -> logs of that pod
```

- **Metrics** (Prometheus): ingress, pods, DB, synthetic checks, SLOs
- **Logs** (Loki): every pod, **Drilldown -> Logs**
- **Traces** (Tempo): **Drilldown -> Traces**, or Explore -> Tempo -> **Service graph**

Known bug in a trace: `pg.connect` ~40 ms vs query ~1 ms - new DB connection per request.

## SLOs

4 SLOs per environment: page journey, 5xx, latency, API. Burn-rate alerts (page / ticket), error budget policy: [docs/slo.md](docs/slo.md).
Every alert -> runbook: [docs/runbooks](docs/runbooks).

## Known bugs

Grafana -> **Known bugs (dev)**. Red there = expected. Alerts with label `bug` fire BY DESIGN.

| Bug | Detected by |
|---|---|
| `web-error-handler` - 404 page throws | Synthetic check, stack traces in logs |
| `api-connection-per-request` - DB login per request | DB logins in logs, `pg.connect` span in every trace, CPU (`scenario:load`) |
| `api-request-uuid` - field web expects is missing | API contract check |
| `api-no-response` - DB error = API never answers | Logs, API check, 5 s trace (`scenario:db-outage`) |
| `deprecated-node-api` | Warning in logs |
| web crashes on empty API response | Container restarts, unit test `test.failing` |
| web without `API_HOST` - every page fails | Page check, 5xx at ingress |
| Vulnerable deps | CI report, Security tab |

## Telegram alerts

1. @BotFather -> `/newbot` -> token
2. `mise run telegram` - paste token, write to bot. Chat id found automatically, token ENCRYPTED
3. Commit `cluster/telegram/secret.enc.yaml` (+ `.sops.yaml`). `mise run prod` turns alerts on

Only CRITICAL alerts of `prod`. BACK UP `~/.config/sops/age/keys.txt` - without it file is unreadable.

## Workflow

- `feat/*`, `fix/*` -> PR to `develop` (squash). `develop` -> `main` = release (merge commit)
- Commits: [Conventional](https://www.conventionalcommits.org), short, Capitalized: `feat: Add X`, `fix(api): Fix Y`
- Release: `mise run release` (or exact: `mise run release 2.0.0`) -> merge PR. CI tags `vX.Y.Z`, images & GitHub Release. Argo CD deploys `main`

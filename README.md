# K8S Platform

[![CI](https://github.com/thejondaw/k8s-platform/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/thejondaw/k8s-platform/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/thejondaw/k8s-platform)](https://github.com/thejondaw/k8s-platform/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**Incident training ground on Kubernetes.** Production-grade platform + apps buggy BY DESIGN. **$0, runs on a laptop.**

## Goal

On-call engineers learn on real incidents - slow & expensive. This project gives a safe place to practice:

1. A production-grade platform: GitOps delivery, SLOs, alerts, metrics, logs, traces
2. A small app with known bugs left **ON PURPOSE** - code is never fixed
3. The platform must DETECT every bug: break something, get the alert, follow the runbook, prove the root cause with data

Same images, charts & alerts in `dev` and `prod` - only values differ.

## The app

| Service | Role                                                          | Stack                      |
| ------- | ------------------------------------------------------------- | -------------------------- |
| **web** | **Frontend** - public site, server-rendered pages, calls api  | Node.js, Express, Jade     |
| **api** | **Backend** - internal REST API, reads time from the database | Node.js, Express, pg       |
| **db**  | Database                                                      | PostgreSQL (CloudNativePG) |

```
browser ──> web (frontend) ──> api (backend) ──> PostgreSQL
```

## Stack

In the order a change & a request flow through it:

| Stage                              | Tools                                                                                           |
| ---------------------------------- | ----------------------------------------------------------------------------------------------- |
| 1. Environment                     | Ansible, mise, Docker                                                                           |
| 2. Infrastructure                  | Kubernetes (k3d / kind), Helm, Skaffold, SOPS + age                                             |
| 3. Delivery (code -> prod)         | Git & GitHub, lefthook, GitHub Actions, Trivy, GHCR, cosign, cocogitto, Argo CD, CloudNativePG  |
| 4. Request (user -> data)          | Traefik, NetworkPolicy, OpenTelemetry                                                           |
| 5. Detection (failure -> engineer) | Blackbox exporter, Prometheus, Sloth, Alertmanager, Telegram, Grafana, Loki + Fluent Bit, Tempo |
| 6. Developer platform              | Backstage, golden path template                                                                 |

## How it works

### 1. Environment

```
Ansible ──> Docker + mise on the host ──> mise installs every tool, pinned
```

| Tool        | What it does                                                                                                  |
| ----------- | ------------------------------------------------------------------------------------------------------------- |
| **Ansible** | Prepares the host: Docker, docker group, mise in shell. One command, idempotent                               |
| **mise**    | Installs all CLI tools at exact versions (`mise.lock`) & runs project tasks: `mise run up`, `mise run deploy` |
| **Docker**  | Runs containers: the cluster nodes & image builds                                                             |

### 2. Infrastructure

```
Docker ──> Kubernetes node (k3d or kind)
             ├─ namespace dev          apps, deployed by Skaffold
             ├─ namespace prod         apps, deployed by Argo CD from branch main
             ├─ namespace monitoring   Prometheus, Grafana, Loki, Tempo, Alertmanager
             ├─ namespace traefik      ingress
             └─ namespace argocd, cnpg-system, backstage
```

| Tool               | What it does                                                                                                                                                                                                                                            |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Kubernetes**     | Runs containers, restarts failed ones, connects them by network. Local cluster in Docker: **k3d** (k3s, default) or **kind** (upstream Kubernetes, `CLUSTER_PROVIDER=kind`). CI runs end-to-end tests on BOTH - platform isn't tied to one distribution |
| **Local registry** | `localhost:5001` - images built on the laptop, pulled by the cluster                                                                                                                                                                                    |
| **Helm**           | Packages Kubernetes manifests as charts. ONE chart for every service (`deploy/charts/app`), envs differ by values: prod = 3 replicas, dev = 1                                                                                                           |
| **Skaffold**       | Dev loop for namespace `dev`: build image -> push -> deploy with Helm. `mise run dev` syncs edited files into the running pod - no rebuild                                                                                                              |
| **SOPS + age**     | Secrets encrypted in Git (Telegram bot token). Private key stays on the host: `~/.config/sops/age/keys.txt`                                                                                                                                             |

### 3. Delivery: code -> prod

```
commit ──> lefthook ──> PR ──> GitHub Actions ──> image in GHCR ──> merge to main ──> Argo CD ──> prod
           lint         lint, tests, build,         signed + SBOM      release vX.Y.Z    syncs cluster
                        CVE scan, E2E (k3d + kind)                                       to Git
```

| Tool               | What it does                                                                                                                                                   |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Git & GitHub**   | Code & history. Every change goes through a pull request: `feat/*` -> `develop` -> `main`                                                                      |
| **lefthook**       | Git hooks: linters & secret scan BEFORE a commit is created                                                                                                    |
| **GitHub Actions** | CI - the real gate: linters, unit tests, image build, CVE scan, end-to-end tests in a fresh cluster. Red = merge blocked                                       |
| **Trivy**          | Scans images & manifests for known vulnerabilities & misconfigurations                                                                                         |
| **GHCR**           | GitHub container registry - published images                                                                                                                   |
| **cosign**         | Signs every image & attaches SBOM (list of everything inside). Keyless, via GitHub OIDC                                                                        |
| **cocogitto**      | Next version from Conventional Commits, release notes                                                                                                          |
| **Argo CD**        | GitOps: keeps namespace `prod` equal to branch `main`. Deploy = merge, nobody runs `kubectl apply` by hand. ApplicationSet creates one app per `apps/*` folder |
| **CloudNativePG**  | PostgreSQL operator: creates the DB cluster (prod: 3 instances with automatic failover), generates passwords                                                   |

### 4. Request: user -> data

```
browser ──> Traefik ──> web ──> api ──> PostgreSQL
            ingress      └ NetworkPolicy: only web -> api, only api -> db
                         └ OpenTelemetry: one trace across every hop
```

| Tool              | What it does                                                                                                         |
| ----------------- | -------------------------------------------------------------------------------------------------------------------- |
| **Traefik**       | Ingress controller: routes `*.localhost:8080` to services by host name. Starts every trace & exports request metrics |
| **NetworkPolicy** | Firewall inside the cluster: each pod accepts traffic ONLY from who needs it                                         |
| **OpenTelemetry** | Operator injects tracing into Node.js pods - app code UNCHANGED. Collector sends traces to Tempo                     |

### 5. Detection: failure -> engineer

```
DB down ──> Blackbox check fails ──> Prometheus ──> SLO burn-rate alert ──> Alertmanager ──> Telegram
                                                                                                │
         root cause <── Grafana: metrics + logs + traces <── runbook <──────────────────────────┘
```

| Tool                  | What it does                                                                                                                                                                                      |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Blackbox exporter** | Synthetic checks: every 30 s requests pages & API like a real user                                                                                                                                |
| **Prometheus**        | Collects metrics from everything (ingress, pods, DB, checks), evaluates alert rules                                                                                                               |
| **Sloth**             | Turns SLO specs (`apps/*/slo.yaml`) into Prometheus rules. SLO = target, e.g. 99% successful over 30 days. Burn-rate alert fires when the error budget burns too fast - not on every single error |
| **Alertmanager**      | Groups & deduplicates alerts, sends critical `prod` alerts to Telegram with a runbook link                                                                                                        |
| **Runbooks**          | One per alert: meaning, checks, fix - [docs/runbooks](docs/runbooks)                                                                                                                              |
| **Grafana**           | Dashboards & search across all three signals                                                                                                                                                      |
| **Loki + Fluent Bit** | Logs: Fluent Bit collects every container's output, Loki stores it. Shows WHY - the error text                                                                                                    |
| **Tempo**             | Traces: shows WHERE - which hop is slow or failing. Builds service graph & metrics                                                                                                                |

Metrics say WHAT is broken, logs say WHY, traces say WHERE - linked in Grafana (metric -> trace -> logs of that pod).

### 6. Developer platform

| Tool            | What it does                                                                                                                                                                                                                   |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Golden path** | `mise run service:new NAME` -> new service with Dockerfile, chart values, Skaffold module, SLO, alerts, catalog entry. Service = folder: CI, Argo CD & tests find it automatically. [docs/golden-path.md](docs/golden-path.md) |
| **Backstage**   | Developer portal: service catalog, owners, links to dashboards, Kubernetes view, **New service** form -> PR. Optional. [docs/backstage.md](docs/backstage.md)                                                                  |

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

Other drill: `mise run scenario:load` (DB connection per request -> latency & CPU).

## Known bugs

Grafana -> **Known bugs (dev)**. Red there = expected. Alerts with label `bug` fire BY DESIGN.

| Bug                                                 | Detected by                                                                |
| --------------------------------------------------- | -------------------------------------------------------------------------- |
| `web-error-handler` - 404 page throws               | Synthetic check, stack traces in logs                                      |
| `api-connection-per-request` - DB login per request | DB logins in logs, `pg.connect` span in every trace, CPU (`scenario:load`) |
| `api-request-uuid` - field web expects is missing   | API contract check                                                         |
| `api-no-response` - DB error = API never answers    | Logs, API check, 5 s trace (`scenario:db-outage`)                          |
| `deprecated-node-api`                               | Warning in logs                                                            |
| web crashes on empty API response                   | Container restarts, unit test `test.failing`                               |
| web without `API_HOST` - every page fails           | Page check, 5xx at ingress                                                 |
| Vulnerable deps                                     | CI report, Security tab                                                    |

## SLOs

4 SLOs per environment: page journey, 5xx, latency, API. Multi-window burn-rate alerts (page / ticket), error budget policy: [docs/slo.md](docs/slo.md).

## Security

|              |                                                                     |
| ------------ | ------------------------------------------------------------------- |
| Network      | NetworkPolicy per service, UIs bound to 127.0.0.1 only              |
| Containers   | Non-root, read-only root filesystem, all capabilities dropped       |
| Supply chain | Signed images + SBOM, CVE scans in CI, pinned tool & image versions |
| Secrets      | SOPS-encrypted in Git, DB passwords generated in cluster            |

## Repository organization

### Branches

```
feat/x ──┐  squash
fix/y  ──┼──────────> develop ──────────────> main
docs/z ──┘  (1 PR =   (integration,  merge     (= prod: Argo CD deploys it,
             1 commit) images :develop) commit   every merge = release vX.Y.Z)
```

| Branch                              | Purpose                                                                                | Rules                                                                                 |
| ----------------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| `feat/*`, `fix/*`, `docs/*`, `ci/*` | One change each, short-lived                                                           | Any commits inside - squashed on merge                                                |
| `develop`                           | Integration: everything merged, not released yet. CI publishes images tagged `develop` | PR only, **squash** merge, check `CI OK` required                                     |
| `main`                              | Production. Argo CD keeps namespace `prod` equal to it                                 | PR from `develop` only (`mise run release`), **merge commit**, check `CI OK` required |

Why:

- **Nobody pushes to `develop` / `main` directly** - every change passes CI. Rules as code: [.github/rulesets](.github/rulesets)
- **Squash into `develop`** - one PR = one Conventional Commit (`feat: Add X`), so history reads as a changelog & the next version is computed from it
- **Merge commit into `main`** - a release = one merge commit with the exact tree tested on `develop`. CI doesn't rebuild: it re-tags develop's tested images with the version
- **`main` = prod** - deploy & rollback are Git operations, the cluster never drifts from what's reviewed

### Layout

Organized by **who changes it** & **what it deploys**:

```
apps/<name>/          ONE SERVICE = ONE FOLDER: code, tests, Dockerfile, Helm values, Skaffold module, SLO, catalog entry
templates/            Golden path: new service = copy of templates/service (mise run service:new, Backstage)
deploy/               What runs PER ENVIRONMENT (dev & prod)
  charts/app/           ONE chart for every service - services differ by values only
  charts/database/      PostgreSQL cluster
  charts/checks/        Synthetic checks, alert rules, SLO rules, dashboards
  values/               Per env: local.yaml (dev), prod.yaml
  argocd/               Prod: app-of-apps + ApplicationSet over apps/*
cluster/              What runs ONCE PER CLUSTER (shared platform)
  k3d/, kind/           Cluster config per provider - the ONLY provider-specific part
  platform/             Helm values: ingress, monitoring, logs, tracing, DB operator, Argo CD, Backstage
  telegram/             Alert route + ENCRYPTED bot token
docs/                 SLO & error budget policy, golden path, Backstage, runbook per alert
scripts/              Logic of every mise task - plain bash, readable without mise
ansible/              Host setup (mise run bootstrap)
.github/              CI workflow, branch rulesets, release notes template
catalog-info.yaml     Backstage catalog root
.mise.toml, mise.lock Every tool PINNED + task list - same versions on laptop & CI
lefthook.yml          Git hooks
```

Why:

- **Service = folder** - CI matrix, tests, Skaffold, Argo CD & Backstage discover `apps/*`. Adding a service touches no shared list
- **`cluster/` vs `deploy/`** - platform is installed once per cluster by `mise run up`; apps are deployed per namespace by Skaffold (dev) or Argo CD (prod). Different lifecycle, different owner
- **One chart, values per env** - dev & prod can't drift: same templates, only replicas, resources & hosts differ
- **Provider isolated in `cluster/<provider>/`** - moving to another cluster = new folder, nothing else changes
- **Tasks call `scripts/`** - CI runs the SAME `mise run ...` as the laptop. Works locally = works in CI
- **Generated files committed** (SLO rules) - reviewable in PRs, CI fails if they're stale

## Install

Linux, 8 GB RAM & 15 GB disk min (16 / 30 recommended). Needs `git` & `curl`.

### Ubuntu / Debian / Fedora / Arch

```sh
curl https://mise.run | sh
git clone https://github.com/thejondaw/k8s-platform.git
cd k8s-platform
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
git clone https://github.com/thejondaw/k8s-platform.git
cd k8s-platform && ~/.local/bin/mise trust
```

kind needs `/lib/modules` - not on NixOS. Use k3d (default).

## Usage

**Log out & back in** first - docker group & mise apply only to NEW sessions.

```sh
cd k8s-platform        # Installs everything else (~2 min first time)
mise run doctor        # Check: all green?
mise run up            # Cluster + platform
mise run deploy        # Apps -> namespace dev
mise run prod          # Argo CD + prod from main. Prints all URLs
mise run backstage     # Optional: developer portal (~1 GB RAM)
```

### Commands

All: `mise tasks`

| `mise run ...`                         | What                                                                             |
| -------------------------------------- | -------------------------------------------------------------------------------- |
| `bootstrap`                            | Host setup: Docker, mise in shell (Ansible)                                      |
| `up` / `stop` / `down`                 | Cluster: create / pause / DELETE. k3d by default, `CLUSTER_PROVIDER=kind` - kind |
| `dev`                                  | Dev loop (file sync)                                                             |
| `deploy` / `e2e`                       | Prod-like deploy to `dev` / end-to-end checks                                    |
| `urls`                                 | Addresses & passwords                                                            |
| `scenario:db-outage` / `scenario:load` | Reproduce bugs, watch Grafana                                                    |
| `service:new NAME`                     | New service from template: [golden path](docs/golden-path.md)                    |
| `slo`                                  | SLO specs -> Prometheus rules                                                    |
| `prod` / `prod:remove`                 | Argo CD + namespace `prod` from `main`                                           |
| `backstage`                            | Developer portal                                                                 |
| `telegram` / `telegram:test`           | Set up Telegram alerts / test alert                                              |
| `lint` / `test` / `report`             | Same as CI                                                                       |
| `release:preview` / `release`          | Next version / PR `develop` -> `main`                                            |

### URLs

|              |                                                                                                 |
| ------------ | ----------------------------------------------------------------------------------------------- |
| App dev      | http://web.localhost:8080                                                                       |
| App prod     | http://web.prod.localhost:8080                                                                  |
| Grafana      | http://grafana.localhost:8080 - **Drilldown -> Logs / Traces**. SLOs: **High level Sloth SLOs** |
| Prometheus   | http://prometheus.localhost:8080                                                                |
| Alertmanager | http://alertmanager.localhost:8080                                                              |
| Argo CD      | http://argocd.localhost:8080                                                                    |
| Backstage    | http://backstage.localhost:8080 - enter as guest                                                |

Listens on 127.0.0.1 ONLY - apps are vulnerable.
Other machine: `ssh -N -L 8081:localhost:8080 host`, then http://web.localhost:8081

### Telegram alerts

1. @BotFather -> `/newbot` -> token
2. `mise run telegram` - paste token, write to bot. Chat id found automatically, token ENCRYPTED
3. Commit `cluster/telegram/secret.enc.yaml` (+ `.sops.yaml`). `mise run prod` turns alerts on

Only CRITICAL alerts of `prod`. BACK UP `~/.config/sops/age/keys.txt` - without it file is unreadable.

### Release

`mise run release` (or exact: `mise run release 2.0.0`) -> merge the PR. CI tags `vX.Y.Z`, re-tags tested images, creates GitHub Release. Argo CD deploys `main`.
Commits: [Conventional](https://www.conventionalcommits.org), short, Capitalized: `feat: Add X`, `fix(api): Fix Y`

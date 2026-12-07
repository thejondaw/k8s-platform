# Backstage: developer portal

OPTIONAL (~1 GB RAM). Official image `ghcr.io/backstage/backstage` + config - no own build.

```sh
mise run backstage   # http://backstage.localhost:8080, enter as guest
```

| Page | What |
|---|---|
| Catalog | System `local-k8s-platform`, team `platform`, database `db`, every service. Links: SLO dashboard, Argo CD, runbook |
| Service -> Kubernetes | dev & prod pods, restarts, errors (read-only ServiceAccount) |
| Create -> New service | Golden path from the browser -> PR with `apps/<name>` |

## Catalog

Read from GitHub, branch `main`: [catalog-info.yaml](../catalog-info.yaml) -> `apps/*/catalog-info.yaml`.
New service = new folder -> in catalog after merge, nothing to register.
Other branch: `BACKSTAGE_BRANCH=develop mise run backstage`. Branch with "/" (feat/x) breaks GitHub reader - use commit SHA.

## New service from the portal

Same templates as `mise run service:new` ([golden path](golden-path.md)). Needs a GitHub token to open the PR:

1. GitHub -> Settings -> Developer settings -> Fine-grained token, THIS repo only: Contents & Pull requests - read/write
2. `BACKSTAGE_GITHUB_TOKEN=github_pat_... mise run backstage` (stored as Secret `backstage/backstage-github`, NOT in Git)

Without token: catalog works but may hit GitHub API limit (60 req/h), template can't open PRs.

## Not production

Guest login for everyone, permissions allow-all - fine for a local portal on 127.0.0.1.
Real setup: GitHub/OIDC sign-in, permission policy, own image with plugins (Argo CD, Grafana cards).

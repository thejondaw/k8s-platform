# SLOs

What users get, in numbers. Spec per service: `apps/<name>/slo.yaml` -> `mise run slo` -> Prometheus rules (Sloth).
Same SLOs in `dev` & `prod`. Period: 30 days.

| SLO | Objective | SLI | Budget / 30 d |
|---|---|---|---|
| `web-journey` | 99% | Synthetic check: page shows time from DB (web -> api -> PostgreSQL) | ~7 h 12 min |
| `web-requests` | 99.5% | Ingress requests without 5xx (Traefik) | 0.5% of requests |
| `web-latency` | 99% | Ingress requests < 300 ms (Traefik) | 1% of requests |
| `api-availability` | 99% | Synthetic check: `/api/status` answers within 5 s | ~7 h 12 min |
| `<service>-availability` | 99% | Golden path services: `/healthz` answers within 5 s | ~7 h 12 min |

Grafana: **High level Sloth SLOs** (all) & **SLO / Detail** (one, with burn rate & budget left).

## Alerts

Multi-window, multi-burn-rate ([Google SRE Workbook](https://sre.google/workbook/alerting-on-slos/)). Fires on how FAST budget burns, not on every blip:

| Severity | Windows (both must burn) | Burn rate | Budget gone in |
|---|---|---|---|
| page `critical` | 5 m & 1 h / 30 m & 6 h | 14.4x / 6x | 2 days / 5 days |
| ticket `warning` | 2 h & 1 d / 6 h & 3 d | 3x / 1x | 10 days / 30 days |

`critical` in `prod` -> Telegram, with runbook link. Every alert has a runbook: [`runbooks/`](runbooks).

Fresh cluster: startup (API before DB) counts against the budget - real downtime. Settles in ~30 min.

## Error budget policy

| Budget left | What we do |
|---|---|
| > 50% | Ship features. Experiments ok (`scenario:*`) |
| 0-50% | Every release has a rollback plan. Root cause of the burn = ticket |
| < 0% | Feature freeze for the service: ONLY reliability fixes until budget is back. Postmortem |

Page alert = postmortem, blameless: what happened, timeline, why detection took that long, action items.

## Change an SLO

1. Edit `apps/<service>/slo.yaml`
2. `mise run slo` - regenerates `deploy/charts/checks/rules/slo/`
3. Commit both. CI fails if rules are stale (`mise run lint:rules`)

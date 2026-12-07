# WebRequestsBudgetBurn

**Severity:** page: critical / ticket: warning  
**Source:** SLO `web-requests` (99.5% / 30 days) - Traefik `traefik_service_requests_total`, 5xx = error

## Meaning

Real visitor requests through the ingress end with 5xx too often.

## Impact

Users see error pages. Unlike the synthetic check this counts EVERY request - real traffic impact.

## Diagnose

1. Grafana -> **SLO / Detail**, `<ns>-web` / `requests`.
2. Which status? Prometheus:
   ```promql
   sum by (code) (rate(traefik_service_requests_total{service="<ns>-web-http@kubernetes"}[5m]))
   ```
   - `502/504` -> web pods not ready or hanging -> `kubectl -n <ns> get pods`, `AppContainerRestarted`?
   - `500` -> web throws -> logs `{namespace="<ns>", app="web"} | stream="stderr"`

## Fix

- Crash loop after deploy -> revert on `main`.
- web can't reach api -> check `API_HOST` in `deploy/values/web.yaml` and NetworkPolicy of api.

## Known bug

web crashes on an empty API response (`body[0]` of undefined) - container restarts, 502 meanwhile. `web-error-handler`: every 404 becomes a 500-ish bare "Not Found".

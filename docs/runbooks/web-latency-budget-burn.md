# WebLatencyBudgetBurn

**Severity:** page: critical / ticket: warning  
**Source:** SLO `web-latency` (99% of requests < 300 ms / 30 days) - Traefik request duration histogram

## Meaning

Too many requests are slower than 300 ms.

## Impact

Pages slow. Slowness is the first sign of saturation - errors usually follow.

## Diagnose

1. Grafana -> **SLO / Detail**, `<ns>-web` / `latency`.
2. p99 latency:
   ```promql
   histogram_quantile(0.99, sum by (le) (rate(traefik_service_request_duration_seconds_bucket{service="<ns>-web-http@kubernetes"}[5m])))
   ```
3. Slow request -> its trace: Grafana -> **Explore -> Prometheus**, query above, click an exemplar dot -> Tempo. Or **Drilldown -> Traces**, sort by duration. The longest span is the culprit.
4. Where is the time spent? CPU throttling of api/web/postgresql: Grafana -> **Kubernetes / Views / Pods**. DB logins per minute: `APIConnectionPerRequest` firing?

## Fix

- Load spike -> scale: `replicaCount` in `deploy/values/<env>.yaml`.
- DB slow -> check CPU limits of the `db` cluster (`deploy/charts/database/values.yaml`).

## Known bug

`api-connection-per-request`: every request opens a new DB connection with password hashing (SCRAM) - CPU & latency grow with load. Reproduce: `mise run scenario:load`.

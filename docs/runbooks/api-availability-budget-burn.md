# APIAvailabilityBudgetBurn

**Severity:** page: critical / ticket: warning  
**Source:** SLO `api-availability` (99% / 30 days) - synthetic check `api-status` (answer with DB time within 5 s)

## Meaning

`/api/status` fails or hangs often enough to burn the error budget too fast.

## Impact

web depends on api for every page - api budget burn = web journey burn.

## Diagnose

1. Grafana -> **SLO / Detail**, `<ns>-api` / `availability`.
2. Check duration ~5 s = hanging, not failing (known bug below):
   ```promql
   probe_duration_seconds{namespace="<ns>", check="api-status"}
   ```
3. DB:
   ```sh
   kubectl -n <ns> get cluster.postgresql.cnpg.io db   # STATUS: "Cluster in healthy state"?
   kubectl -n <ns> get pods -l cnpg.io/cluster=db
   ```
4. Logs `{namespace="<ns>", app="api"} |~ "Error"`.

## Fix

- DB down -> [api-database-errors](api-database-errors.md).
- api pods not ready -> `kubectl -n <ns> describe pod -l app.kubernetes.io/name=api` (readiness = DB reachable).

## Known bug

`api-no-response`: DB error = request never answered. Reproduce: `mise run scenario:db-outage`.

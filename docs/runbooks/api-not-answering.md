# APINotAnswering

**Severity:** critical  
**Source:** Synthetic check `api-status` failing for 2 min

## Meaning

`/api/status` doesn't answer with the time from the database within 5 s.

## Impact

Every page of web fails.

## Diagnose

1. `probe_duration_seconds{namespace="<ns>", check="api-status"}` ~5 s = API hangs (known bug).
2. Hanging request in traces: Grafana -> **Drilldown -> Traces**, TraceQL `{resource.service.name="api" && duration > 4s}` - span lasts until the caller gives up (~5 s): the API never answered.
3. ```sh
   kubectl -n <ns> get cluster.postgresql.cnpg.io db   # STATUS: "Cluster in healthy state"?
   kubectl -n <ns> get pods -l cnpg.io/cluster=db
   ```
4. Logs `{namespace="<ns>", app="api"} |~ "Error (acquiring client|executing query)"`.

## Fix

DB down -> [api-database-errors](api-database-errors.md). DB up but API still hangs -> restart: `kubectl -n <ns> rollout restart deploy/api`.

## Known bug

`api-no-response` (apps/api/src/app.js): logs the DB error and never responds.

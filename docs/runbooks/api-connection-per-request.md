# APIConnectionPerRequest

**Severity:** warning (known bug)  
**Source:** Loki: PostgreSQL `connection authorized` for user `app` > 1 per minute, for 5 min

## Meaning

The API opens a new DB connection for every request instead of a pool.

## Impact

CPU & latency per request (TCP + SCRAM). Under load: "too many clients" -> errors.

## Diagnose

Grafana -> **Known bugs (<ns>)**: logins per minute vs requests per minute. `mise run scenario:load` shows the growth.

Trace shows it per request: Grafana -> **Drilldown -> Traces**, service `api` -> any trace: `pg.connect` (~40 ms) is far longer than the query itself (~1 ms).

## Fix

One `pg.Pool` per process (NOT done here - bug kept on purpose). Mitigate: PgBouncer (CloudNativePG `Pooler`).

## Known bug

`api-connection-per-request` (apps/api/src/app.js).

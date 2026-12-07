# APIDatabaseErrors

**Severity:** critical  
**Source:** Loki: `Error acquiring client` / `Error executing query` in api logs

## Meaning

The API can't reach PostgreSQL.

## Impact

Every request to the API hangs (known bug) -> web pages hang -> journey SLO burns.

## Diagnose

```sh
kubectl -n <ns> get cluster.postgresql.cnpg.io db   # STATUS: "Cluster in healthy state"?
kubectl -n <ns> get pods -l cnpg.io/cluster=db
kubectl -n <ns> logs -l cnpg.io/cluster=db --tail=50
kubectl -n <ns> get events --sort-by=.lastTimestamp | tail -20
```
Primary pod pending? `kubectl -n <ns> describe pod db-1` (PVC, node resources).

## Fix

- Instance down -> CloudNativePG fails over to a replica (prod: 3 instances). dev has 1 instance - wait for restart.
- Fired once right after a fresh deploy = API started before DB, resolves itself.
- Disk full -> `storage.size` in `deploy/values/<env>.yaml`.

## Known bug

`api-no-response`: on these errors the API never answers. Reproduce: `mise run scenario:db-outage`.

# WebJourneyBudgetBurn

**Severity:** page: critical (budget gone in < 5 days) / ticket: warning (slow leak). Windows: [SLOs](../slo.md#alerts)  
**Source:** SLO `web-journey` (99% / 30 days) - synthetic check `web-page`, every 30 s

## Meaning

The page check fails often enough to burn the error budget too fast. The check passes only when web -> api -> PostgreSQL all work.

## Impact

Visitors get no page or a page without data. At page burn rate the whole monthly budget (~7 h of failures) is gone in 2-5 days.

## Diagnose

1. Grafana -> **SLO / Detail**, service `<ns>-web`, SLO `journey`: when did the burn start, how much budget is left?
2. Which hop fails - same time window:
   - `APINotAnswering` firing? -> API or DB, go to [api-availability-budget-burn](api-availability-budget-burn.md)
   - `WebServerErrors` / `AppContainerRestarted` firing? -> web itself
3. Logs: Grafana -> **Drilldown -> Logs**, `namespace=<ns>`, errors first.
4. ```sh
   kubectl -n <ns> get pods
   kubectl -n <ns> get cluster.postgresql.cnpg.io db   # STATUS: "Cluster in healthy state"?
   kubectl -n <ns> get pods -l cnpg.io/cluster=db
   ```

## Fix

- DB down -> see [api-database-errors](api-database-errors.md). Recovery of CloudNativePG is automatic (failover), API recovers when DB is back.
- Bad deploy (started right after a merge) -> roll back: revert the commit on `main`, Argo CD syncs in ~1 min.
- Budget spent -> [error budget policy](../slo.md#error-budget-policy): reliability work before features.

## Known bug

`api-no-response`: on a DB error the API never answers, so web waits forever - one DB blip = long outage. Reproduce: `mise run scenario:db-outage`.

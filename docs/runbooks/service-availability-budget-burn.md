# ServiceAvailabilityBudgetBurn

**Severity:** page: critical / ticket: warning. Windows: [SLOs](../slo.md#alerts)  
**Source:** SLO `availability` (99% / 30 days) of a golden path service - synthetic check `<service>-health` calls `/healthz` every 30 s

Label `service` = which one. Every service made by `mise run service:new` gets this alert.

## Meaning

`/healthz` fails or takes > 5 s often enough to burn the error budget too fast.

## Impact

Callers of the service get errors. Page burn rate: monthly budget (~7 h) gone in 2-5 days.

## Diagnose

1. Grafana -> **SLO / Detail**, service `<ns>-<service>`: when did it start, budget left?
2. ```sh
   kubectl -n <ns> get pods -l app.kubernetes.io/name=<service>    # Running? Restarts?
   kubectl -n <ns> describe pod -l app.kubernetes.io/name=<service> # Readiness failures, OOMKilled
   ```
3. Check result & time: `probe_success{namespace="<ns>", check="<service>-health"}`, `probe_duration_seconds{...}`
4. Logs `{namespace="<ns>", app="<service>"}`, traces: **Drilldown -> Traces**, service `<service>`
5. Started right after a merge? Argo CD -> `prod-<service>` -> History

## Fix

- Bad release -> revert the commit on `main`, Argo CD syncs in ~1 min
- Crash / OOM -> logs `--previous`, raise `resources` in `apps/<service>/values.yaml`
- NetworkPolicy blocks the probe -> `blackbox-exporter` must stay in `networkPolicy.allowFromApps`

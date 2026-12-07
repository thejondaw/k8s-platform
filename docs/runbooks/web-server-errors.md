# WebServerErrors

**Severity:** critical  
**Source:** > 5% of ingress requests to web end with 5xx, for 5 min

## Meaning

Real traffic gets server errors.

## Impact

Users see errors. Budget view: [web-requests-budget-burn](web-requests-budget-burn.md).

## Diagnose

```promql
sum by (code) (rate(traefik_service_requests_total{service="<ns>-web-http@kubernetes"}[5m]))
```
502/504 = pods not ready / hanging, 500 = app throws (logs `{namespace="<ns>", app="web"} | stream="stderr"`).

## Fix

See [web-requests-budget-burn](web-requests-budget-burn.md#fix).

# WebPageBroken

**Severity:** critical  
**Source:** Synthetic check `web-page` failing for 2 min

## Meaning

The page doesn't show the time from the database right now.

## Impact

Visitors see no page. Fast signal (2 min) - the SLO alert [web-journey-budget-burn](web-journey-budget-burn.md) says how much it costs.

## Diagnose

1. Grafana -> **Known bugs (<ns>)**: which other checks are red?
2. `APINotAnswering` too -> API/DB. Only this one -> web.
3. `kubectl -n <ns> get pods`, logs `{namespace="<ns>", app="web"}`.

## Fix

Same as [web-journey-budget-burn](web-journey-budget-burn.md#fix).

# WebErrorHandlerThrows

**Severity:** warning (known bug)  
**Source:** Loki: `ERR_INVALID_ARG_TYPE` in web stderr

## Meaning

The error handler of web throws on every error page.

## Impact

See [web-error-page-broken](web-error-page-broken.md).

## Diagnose

Grafana -> Drilldown -> Logs: `{namespace="<ns>", app="web"} | stream="stderr"`.

## Fix

See [web-error-page-broken](web-error-page-broken.md).

## Known bug

`web-error-handler`.

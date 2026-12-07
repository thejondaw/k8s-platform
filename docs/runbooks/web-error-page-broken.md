# WebErrorPageBroken

**Severity:** warning (known bug)  
**Source:** Synthetic check `web-error-page`: a missing page must show the app's 404 page

## Meaning

Missing pages get a bare "Not Found" instead of the app layout.

## Impact

Cosmetic for users, but every 404 throws inside web.

## Diagnose

Logs `{namespace="<ns>", app="web"} | stream="stderr" |= "ERR_INVALID_ARG_TYPE"`.

## Fix

Code fix in apps/web/src/app.js (NOT done here - bug kept on purpose).

## Known bug

`web-error-handler`: `res.render()` gets an object instead of a template name.

# APIResponseLacksRequestUUID

**Severity:** warning (known bug)  
**Source:** Synthetic check `api-contract`: response must contain `request_uuid`

## Meaning

The API breaks the contract web relies on.

## Impact

None visible today - a broken contract waiting to surface.

## Diagnose

```sh
kubectl -n <ns> exec deploy/web -- wget -qO- http://api/api/status
```

## Fix

Add the field in the API or stop reading it in web (NOT done here - bug kept on purpose).

## Known bug

`api-request-uuid`: web reads `body[0].request_uuid`, the API never sends it.

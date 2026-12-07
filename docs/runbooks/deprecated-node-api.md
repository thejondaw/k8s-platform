# DeprecatedNodeAPI

**Severity:** info (known bug)  
**Source:** Loki: `DeprecationWarning` in any app log, 24 h

## Meaning

Old dependencies use Node.js APIs a future runtime may remove.

## Impact

None today. Next Node.js upgrade may break the app.

## Diagnose

`{namespace="<ns>"} |= "DeprecationWarning"`

## Fix

Upgrade dependencies (express 4.13) before upgrading Node.js.

## Known bug

`deprecated-node-api`.

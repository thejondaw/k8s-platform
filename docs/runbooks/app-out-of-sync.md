# AppOutOfSync

**Severity:** warning  
**Source:** Argo CD `argocd_app_info{sync_status!="Synced"}` for 15 min

## Meaning

Cluster differs from Git and Argo CD can't fix it.

## Impact

The last merge to `main` is NOT deployed.

## Diagnose

Argo CD UI -> app -> **Sync status** / **Events**. Common: manifest rejected by API server, missing values file, chart error.

## Fix

Fix in Git (new PR) - manual changes in cluster are reverted (selfHeal).

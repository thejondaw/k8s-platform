# AppUnhealthy

**Severity:** critical  
**Source:** Argo CD `argocd_app_info{health_status!="Healthy"}` for 15 min

## Meaning

Deployed, but not working.

## Impact

Prod degraded since the last sync.

## Diagnose

```sh
kubectl -n prod get pods
kubectl -n prod describe pod <pod>    # ImagePullBackOff? CI published sha-<commit>?
```

## Fix

Image missing -> wait for CI `publish` / re-run it. Bad release -> revert on `main`.

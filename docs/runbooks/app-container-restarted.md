# AppContainerRestarted

**Severity:** warning  
**Source:** `kube_pod_container_status_restarts_total` grew in 15 min

## Meaning

A container crashed or failed its liveness check.

## Impact

Requests to that pod fail until it's back. Repeated = CrashLoopBackOff.

## Diagnose

```sh
kubectl -n <ns> get pods                        # RESTARTS, STATUS
kubectl -n <ns> logs <pod> --previous           # Logs BEFORE the crash
kubectl -n <ns> describe pod <pod>              # OOMKilled? Liveness failed?
```

## Fix

OOMKilled -> raise memory limit in `deploy/values/<app>.yaml`. App crash -> fix code or revert the deploy.

## Known bug

web exits on an empty or unexpected API response (`body[0]` of undefined, apps/web/src/routes/index.js).

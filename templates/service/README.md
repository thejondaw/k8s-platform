# ${{ values.name }}

Created by `mise run service:new ${{ values.name }}` - golden path: [docs/golden-path.md](../../docs/golden-path.md).

| File | What |
|---|---|
| `src/server.js` | Code. `GET /` - JSON, `GET /healthz` - health |
| `tests/` | `npm test` (node --test, no dependencies) |
| `Dockerfile` | prod (default) & dev loop stages |
| `values.yaml` | Deploy: env, probes, NetworkPolicy, synthetic check |
| `skaffold.yaml` | `mise run deploy` / `mise run dev` |
| `slo.yaml` | SLO 99% availability -> burn-rate alerts. After edit: `mise run slo` |
| `catalog-info.yaml` | Backstage catalog |

In cluster: `http://${{ values.name }}.<namespace>.svc`. Traces, logs, metrics - automatic.

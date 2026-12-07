# Golden path: new service

One command (or Backstage -> **Create -> New service**) -> service with build, deploy, probes, NetworkPolicy, traces, logs, SLO, burn-rate alerts, runbook & catalog entry.
Service = folder. No list to edit anywhere: platform finds services by folder.

```sh
mise run service:new payments   # apps/payments from templates/service
mise run deploy                 # Build & deploy to dev
git add apps/payments deploy/charts/checks/rules/slo/payments.yaml
git commit -m "feat(payments): Add service"   # PR -> develop -> release -> main = prod
```

## Service = folder

```
apps/<name>/
  src/, tests/        Code. Template: Node.js 22, NO dependencies, GET / & /healthz
  Dockerfile          prod (default) & dev loop stages, non-root, read-only root
  values.yaml         Deploy: env, probes, NetworkPolicy, synthetic check
  skaffold.yaml       Build & deploy to dev
  slo.yaml            SLO 99% availability -> mise run slo -> Prometheus rules
  catalog-info.yaml   Backstage
```

## Who finds it

| What | How |
|---|---|
| CI image build, scan, sign, publish | Matrix from `apps/*/Dockerfile` |
| Unit tests, deps, CVE report | Loop over `apps/*` (`mise run test`, `report`) |
| Helm lint & IaC scan | Every `apps/*/values.yaml` x local / prod / dev loop |
| dev (Skaffold) | `scripts/skaffold.sh` generates config from `apps/*/skaffold.yaml` on every run |
| prod (Argo CD) | ApplicationSet: git directory generator `apps/*` -> Application `prod-<name>` |
| Synthetic check | `syntheticCheck` in `values.yaml` -> Probe -> `probe_success{check="<name>-health"}` |
| SLO & alerts | Template ships ready rules (`templates/service-slo`). Edit `slo.yaml` -> `mise run slo` (Sloth) -> `ServiceAvailabilityBudgetBurn{service="<name>"}` |
| Runbook | [service-availability-budget-burn](runbooks/service-availability-budget-burn.md) |
| Traces | `instrumentation.opentelemetry.io/inject-nodejs` annotation in `values.yaml` |
| Logs | Fluent Bit collects every pod |

## Remove a service

Delete `apps/<name>`, `mise run slo`. Merge -> Argo CD deletes `prod-<name>`.

## Templates

`templates/service/` & `templates/service-slo/` use Backstage placeholders (`${{ values.name }}`) - SAME files for `mise run service:new` and Backstage Software Template.

# Runbooks

One per alert. Alert -> `runbook_url` -> here (Alertmanager, Grafana, Telegram). `<ns>` = `dev` or `prod`.

Each: **Meaning** -> **Impact** -> **Diagnose** -> **Fix** -> **Known bug** (if fires by design).

| Alert | Severity | Runbook |
|---|---|---|
| WebJourneyBudgetBurn | page / ticket | [web-journey-budget-burn](web-journey-budget-burn.md) |
| WebRequestsBudgetBurn | page / ticket | [web-requests-budget-burn](web-requests-budget-burn.md) |
| WebLatencyBudgetBurn | page / ticket | [web-latency-budget-burn](web-latency-budget-burn.md) |
| APIAvailabilityBudgetBurn | page / ticket | [api-availability-budget-burn](api-availability-budget-burn.md) |
| ServiceAvailabilityBudgetBurn | page / ticket | [service-availability-budget-burn](service-availability-budget-burn.md) - any golden path service |
| WebPageBroken | critical | [web-page-broken](web-page-broken.md) |
| APINotAnswering | critical | [api-not-answering](api-not-answering.md) |
| WebServerErrors | critical | [web-server-errors](web-server-errors.md) |
| APIDatabaseErrors | critical | [api-database-errors](api-database-errors.md) |
| AppUnhealthy | critical | [app-unhealthy](app-unhealthy.md) |
| AppContainerRestarted | warning | [app-container-restarted](app-container-restarted.md) |
| AppOutOfSync | warning | [app-out-of-sync](app-out-of-sync.md) |
| WebErrorPageBroken | warning, known bug | [web-error-page-broken](web-error-page-broken.md) |
| WebErrorHandlerThrows | warning, known bug | [web-error-handler-throws](web-error-handler-throws.md) |
| APIResponseLacksRequestUUID | warning, known bug | [api-response-lacks-request-uuid](api-response-lacks-request-uuid.md) |
| APIConnectionPerRequest | warning, known bug | [api-connection-per-request](api-connection-per-request.md) |
| DeprecatedNodeAPI | info, known bug | [deprecated-node-api](deprecated-node-api.md) |

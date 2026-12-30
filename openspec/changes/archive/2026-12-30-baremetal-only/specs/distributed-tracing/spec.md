## REMOVED Requirements

### Requirement: Tracing stack is deployed on the large sizing only
**Reason**: The sizings are removed; tracing is part of every deployment.
**Migration**: None; see "The tracing stack is always deployed".

## ADDED Requirements

### Requirement: The tracing stack is always deployed
The tracing stack SHALL be deployed on every cluster, and every tracing-related setting of
the other components SHALL be on.

#### Scenario: Any cluster
- **WHEN** the playbook runs
- **THEN** the `kube-tracing` namespace holds a running trace store, OTLP collector and
  instrumentation operator, and Traefik, Argo CD, Grafana, Loki and Prometheus carry their
  tracing settings

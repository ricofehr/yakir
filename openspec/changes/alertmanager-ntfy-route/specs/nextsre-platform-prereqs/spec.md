# Spec Delta

## ADDED Requirements

### Requirement: NextSRE ntfy authentication secret provisioned idempotently
The `gitops` role SHALL ensure Secret `nextsre-ntfy-auth` exists in namespace `nextsre` with keys `auth-users`, `auth-tokens`, `nextsre-token`, and `alertmanager-token` (bcrypt-hashed accounts and `tk_`-prefixed tokens, `no_log: true`), reusing the monitoring namespace's `alertmanager-ntfy-token` when present and never overwriting an already-populated Secret.

#### Scenario: Fresh cluster rebuild provisions matching ntfy and Alertmanager tokens
- **WHEN** `monitoring` and `gitops` run in sequence on a fresh cluster
- **THEN** `nextsre/nextsre-ntfy-auth` is created with `alertmanager-token` matching `alertmanager-ntfy-token` in the monitoring namespace so Alertmanager publishes to `alerts` without manual intervention

#### Scenario: Replay preserves existing ntfy credentials
- **WHEN** `gitops` runs on a cluster where `nextsre/nextsre-ntfy-auth` already contains all four required keys
- **THEN** the existing Secret is left untouched so human admin passwords and client tokens remain valid

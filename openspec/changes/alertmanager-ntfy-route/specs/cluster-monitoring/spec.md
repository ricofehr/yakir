# Spec Delta

## ADDED Requirements

### Requirement: Alertmanager routes firing and resolved alerts directly to ntfy
Alertmanager SHALL configure a webhook receiver named `ntfy` targeting `http://ntfy.nextsre.svc.cluster.local/alerts?template=alertmanager` with `send_resolved: true` and Bearer auth read from the mounted `alertmanager-ntfy-token` Secret. Alerts matching `severity =~ "warning|critical|fatal"` SHALL route to both `nextsre` (`continue: true`) and `ntfy`.

#### Scenario: Firing alert notifies both NextSRE and ntfy alerts topic
- **WHEN** an alert with severity `warning`, `critical`, or `fatal` fires
- **THEN** Alertmanager dispatches to `nextsre` (`send_resolved: false`) and continues to `ntfy` (`send_resolved: true`) using `Authorization: Bearer <token>` from `/etc/alertmanager/secrets/ntfy/token`

#### Scenario: Resolved alert notifies ntfy without re-triggering NextSRE
- **WHEN** an active alert transitions to `resolved`
- **THEN** Alertmanager sends the resolved notification to `ntfy` (`send_resolved: true`) and does not send it to `nextsre` (`send_resolved: false`)

#### Scenario: Alertmanager ntfy token is provisioned idempotently
- **WHEN** the `monitoring` role runs on a cluster where `alertmanager-ntfy-token` does not yet exist
- **THEN** the role reuses `alertmanager-token` from `nextsre/nextsre-ntfy-auth` if present, or generates a `tk_`-prefixed token otherwise, and never overwrites an existing `alertmanager-ntfy-token` on replay

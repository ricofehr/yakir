# cluster-monitoring Specification

## Purpose
Keeps the cluster's Grafana available across deploys and upgrades.

## Requirements

### Requirement: Grafana rolls out on its single volume
Grafana SHALL run one replica with the `Recreate` strategy, because its dashboards volume
is ReadWriteOnce.

#### Scenario: Upgrade
- **WHEN** the monitoring role changes Grafana's values
- **THEN** the old pod stops before the new one starts, and the new one becomes Ready

### Requirement: Alertmanager routes alerts to NextSRE webhook receiver
Alertmanager SHALL configure a webhook receiver named `nextsre` pointing to `http://gateway.nextsre.svc.cluster.local:9302/api/v1/alerts`.
All HTTP webhook calls to this receiver SHALL authenticate using a Bearer token read from a mounted credentials secret.

#### Scenario: Firing alert routed to NextSRE
- **WHEN** an alert matching the NextSRE route fires
- **THEN** Alertmanager sends an HTTP POST request to the NextSRE gateway URL with `Authorization: Bearer <token>` and `send_resolved: false`

### Requirement: Prometheus defines workload health alerting rules
Prometheus SHALL include alerting rules for core Kubernetes workload failures, specifically pod CrashLoopBackOff and pods failing readiness.

#### Scenario: Pod crash-looping alert fires
- **WHEN** a container in an observed namespace has restart counts increasing while in CrashLoopBackOff
- **THEN** Prometheus evaluates the alert rule to firing and sends it to Alertmanager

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

### Requirement: Grafana restarts on a volume it already wrote
Grafana SHALL start without a root init container that changes the ownership of its data
volume; the pod's `fsGroup` and the volume's own permissions give Grafana write access.

#### Scenario: Restart after the first start
- **WHEN** the Grafana pod is recreated on a data volume where Grafana already created its
  directories
- **THEN** the new pod becomes Ready without an init container failing on those directories

#### Scenario: Fresh volume
- **WHEN** Grafana starts on a new, empty data volume (local-path or Rook block)
- **THEN** Grafana can write to it and becomes Ready

### Requirement: node_exporter collects GPU metrics on a GPU cluster
When GPU support is on, node_exporter SHALL run with its `drm` collector enabled, exposing the
`node_drm_*` metrics (VRAM used and total, busy percentage) of every amdgpu card. When GPU
support is off, node_exporter's arguments SHALL be unchanged from a cluster without this
change.

#### Scenario: GPU cluster
- **WHEN** the monitoring role runs with GPU support on, on a node with amdgpu cards
- **THEN** Prometheus scrapes `node_drm_memory_vram_used_bytes` for each card

#### Scenario: Cluster without GPUs
- **WHEN** the monitoring role runs with GPU support off
- **THEN** the node_exporter DaemonSet carries no `--collector.drm` argument

## ADDED Requirements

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

# Spec Delta

## ADDED Requirements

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

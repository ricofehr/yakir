## ADDED Requirements

### Requirement: The DRA driver runs on the GPU nodes only
Nodes marked `gpu: true` SHALL carry the label `node-restriction.kubernetes.io/yakir-gpu=true` and the other nodes SHALL
not. When some node is not marked, the DRA driver's kubelet plugin SHALL be scheduled only on
labelled nodes; when every node is, the release's values SHALL stay as they were. The label
SHALL use the `node-restriction.kubernetes.io/` prefix, which a node cannot set on itself. GPU support
SHALL be switched on when any node is marked.

#### Scenario: One GPU node among two
- **WHEN** the control plane is marked `gpu: true` and the worker is not
- **THEN** the kubelet plugin runs on the control plane only, and only that node publishes a ResourceSlice

#### Scenario: Single host with --gpu
- **WHEN** the single-host flags include `--gpu`
- **THEN** the one node is marked and labelled, and the driver's release is not upgraded

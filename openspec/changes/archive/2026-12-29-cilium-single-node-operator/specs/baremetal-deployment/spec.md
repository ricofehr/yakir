## ADDED Requirements

### Requirement: Cilium runs one operator replica on the single node

On bare metal, the deployment SHALL run the Cilium operator with one replica, since its
replicas cannot share a node; the VM paths SHALL keep two.

#### Scenario: Bare-metal deployment

- **WHEN** the `cni` role deploys Cilium on bare metal
- **THEN** the operator Deployment has one replica, every Cilium pod becomes Ready and the
  readiness wait passes

#### Scenario: VM deployment

- **WHEN** the `cni` role deploys Cilium on a VM cluster
- **THEN** the operator Deployment keeps two replicas

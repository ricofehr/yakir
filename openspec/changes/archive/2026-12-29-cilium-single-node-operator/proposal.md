# Proposal

## Why

The Cilium chart runs two operator replicas, and no two share a node: the chart requires pod
anti-affinity per host, and they bind the same host ports. On bare metal, the cluster is one node: the second replica stays Pending and
the `cni` role's wait for Cilium's pods times out after 20 minutes, failing the run before
any later role.

## What Changes

- **`cni` role**: new default `cni_cilium_operator_replicas: 2`, passed to the chart as
  `operator.replicas`, refused unless it is a positive integer.
- **`group_vars/leader/cni`**: 1 on bare metal, 2 elsewhere (the VM paths are unchanged).
- **CHANGELOG** entry.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement saying that Cilium runs one operator replica
  on the single node.

## Impact

- Branch: `fix/cilium-single-node-operator`.
- Files: `ansible/roles/cni/defaults/main.yml`, `ansible/roles/cni/tasks/cilium.yml`,
  `ansible/group_vars/leader/cni`, `CHANGELOG/CHANGELOG-1.5.md`.
- VM clusters: the value passed equals the chart default, so Helm sees no change.

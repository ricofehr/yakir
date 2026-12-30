## MODIFIED Requirements

### Requirement: The range given to the platform is an operator input

With cloud-in-k8s on and Cilium as the CNI, `deploy-to-baremetal` SHALL require
`--reserved-pod-range`, the `/16` of pod addresses given to the cloud-in-k8s platform in its
`compute.reservedRanges`, and SHALL pass it as `cni_cilium_reserved_pod_range`, unless
`--no-pod-range-check` turns the guard off. The value SHALL NOT be derived from Cilium's pool.
Both flags SHALL be refused without `--cloud-in-k8s` and `-c cilium`.

#### Scenario: Flag given

- **WHEN** `deploy-to-baremetal` runs with `--cloud-in-k8s -c cilium --reserved-pod-range 10.244.0.0/16`
- **THEN** the playbook gets `cni_cilium_reserved_pod_range=10.244.0.0/16`

#### Scenario: Flag without cloud-in-k8s

- **WHEN** `deploy-to-baremetal` runs with `--reserved-pod-range` or `--no-pod-range-check`,
  and without `--cloud-in-k8s` or with another CNI than Cilium
- **THEN** it stops before the playbook runs

#### Scenario: Nodes spanning several /16s

- **WHEN** `deploy-to-baremetal` runs with `--cloud-in-k8s -c cilium --no-pod-range-check`
- **THEN** the playbook gets `cni_cilium_check_reserved_pod_range=false` and the guard does
  not run; given together with `--reserved-pod-range`, the script stops

### Requirement: Node pod ranges stay inside the range given to the platform

With cloud-in-k8s on, once Cilium is ready, the `cni` role SHALL check that every node has a
CiliumNode with at least one pod range, and that every IPv4 pod range lies inside
`cni_cilium_reserved_pod_range`. Any case where it cannot compare SHALL fail the run, and a
failure SHALL name the node, its range, and the range expected. Without cloud-in-k8s, nothing
is checked. The README SHALL give the same check as a `kubectl` command in the rollout steps.

#### Scenario: All nodes inside the range

- **GIVEN** cloud-in-k8s on, a range of `10.0.0.0/16`, and nodes holding `10.0.0.0/24` to
  `10.0.7.0/24`
- **WHEN** the `cni` role runs
- **THEN** the check passes

#### Scenario: Platform told another range

- **GIVEN** cloud-in-k8s on, a range of `10.244.0.0/16`, and nodes holding `10.0.x.0/24`
- **WHEN** the `cni` role runs
- **THEN** the run fails, and the message names each node, its range, and `10.244.0.0/16`

#### Scenario: Range not given

- **WHEN** `deploy-to-baremetal` runs with `--cloud-in-k8s -c cilium` and no
  `--reserved-pod-range`, or with a value that is not a `/16`
- **THEN** it stops before the playbook runs, and the `cni` role fails the same way when
  the variable is empty

#### Scenario: Nothing to check

- **GIVEN** cloud-in-k8s on, and the CiliumNode API not served, a node without a CiliumNode,
  or a CiliumNode whose pod ranges are absent, null or empty
- **WHEN** the `cni` role runs
- **THEN** the run fails instead of passing on an empty comparison, naming the nodes
  without a range

#### Scenario: cloud-in-k8s off

- **WHEN** the `cni` role runs with `global_cloud_in_k8s_enabled` false
- **THEN** no CiliumNode is read and nothing is checked

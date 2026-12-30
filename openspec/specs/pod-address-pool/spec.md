# pod-address-pool Specification

## Purpose
Where pods get their addresses on a cluster built by this repository: one pod CIDR shared by
kubeadm and every CNI plugin, a running Cilium pool that is never changed, and a guard keeping
the nodes' pod ranges inside the range a platform such as cloud-in-k8s keeps its tenant
subnets off.

## Requirements

### Requirement: Pods are addressed from the cluster's pod CIDR

The deployment SHALL declare the cluster's pod CIDR once, in `global_k8s_pod_cidr`, and use
it for kubeadm's `podSubnet`, Calico's IP pool, Flannel's network and Cilium's native routing
CIDR. On a fresh Cilium install, the `cni` role SHALL set Cilium's cluster-pool IPAM to that
CIDR, with one `/24` per node. The `k8s` role, before `kubeadm init`, and the `cni` role
SHALL refuse a value that is not an IPv4 network from `/8` to `/24`.

#### Scenario: Fresh Cilium install

- **WHEN** the `cni` role installs Cilium on a cluster where it is not yet deployed
- **THEN** Cilium's `cluster-pool-ipv4-cidr` is `global_k8s_pod_cidr`, its
  `cluster-pool-ipv4-mask-size` is `24`, and every pod gets an address inside that CIDR

#### Scenario: Default value unchanged

- **WHEN** `global_k8s_pod_cidr` is not overridden
- **THEN** kubeadm's `podSubnet`, Calico's IP pool, Flannel's network, and Cilium's native
  routing CIDR are `10.244.0.0/16`, as before this change

#### Scenario: Malformed pod CIDR

- **WHEN** `global_k8s_pod_cidr` is not an IPv4 network from `/8` to `/24` (an octet above
  255, a leading zero, host bits set, or a prefix out of range)
- **THEN** the `k8s` role fails before `kubeadm init`, and the `cni` role before deploying
  any plugin

### Requirement: A running Cilium pool is never changed

When Cilium is already deployed (its DaemonSet exists, or `cilium-config` holds a pool), the
`cni` role SHALL pass back to Helm the pool and per-node mask size read from `cilium-config`,
and SHALL NOT change either. When that pool differs from `global_k8s_pod_cidr`, the run SHALL
say that the pool is kept, and go on. When the pool or mask cannot be read, the run SHALL
fail rather than fall back to the pod CIDR.

#### Scenario: Cluster built with the chart's default pool

- **GIVEN** a running Cilium whose `cluster-pool-ipv4-cidr` is `10.0.0.0/8`
- **WHEN** the `cni` role runs with `global_k8s_pod_cidr` at `10.244.0.0/16`
- **THEN** Cilium's pool stays `10.0.0.0/8` with a mask size of `24`, no pod is re-addressed,
  and the run prints a message saying that the pool is kept and that a rebuild is what moves
  it

#### Scenario: Replay on a cluster already on the pod CIDR

- **GIVEN** a running Cilium whose pool is `global_k8s_pod_cidr`
- **WHEN** the `cni` role runs again
- **THEN** the pool is unchanged and no message about the pool is printed

#### Scenario: DaemonSet gone, pool on record

- **GIVEN** no Cilium DaemonSet, and a `cilium-config` whose pool is `10.0.0.0/8`
- **WHEN** the `cni` role runs
- **THEN** Cilium is redeployed with the pool `10.0.0.0/8`, not the pod CIDR

#### Scenario: Running Cilium with an unreadable pool

- **GIVEN** a running Cilium whose `cilium-config` is missing, or holds no pool, or a mask
  that is not a number from 16 to 30
- **WHEN** the `cni` role runs
- **THEN** the run fails before the Helm upgrade, and its message asks for the ConfigMap to
  be restored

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

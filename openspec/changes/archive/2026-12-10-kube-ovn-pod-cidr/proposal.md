# Proposal

## Why

Rolling out the cloud-in-k8s prerequisites showed that Cilium, as this repository deploys it,
does not address pods from kubeadm's `podSubnet` (`10.244.0.0/16`) but from its own
`cluster-pool` default, `10.0.0.0/8`, one `/24` per node. Kube-OVN's chart default subnet,
`10.16.0.0/16`, lies inside that pool and is routed on every node once Kube-OVN is installed.
Cilium hands out its `/24`s in order, so a cluster would need thousands of nodes before the
two actually collide: the overlap is latent. The real defect is the documentation, which
tells the platform to reserve `10.244.0.0/16` and leaves the pool pods actually use, and the
other ranges the nodes route, open to tenant subnets.

## What Changes

- `kube_ovn` role: the default subnet moves to `100.65.0.0/16` (gateway `100.65.0.1`), next
  to Kube-OVN's join network `100.64.0.0/16`, both in the RFC 6598 shared address space and
  out of Cilium's pool.
- README: the ranges Kube-OVN reserves and what they can collide with, a note that pods are
  addressed from Cilium's pool, the full list of ranges to give the platform in
  `compute.reservedRanges` (the in-use slice of the pod pool, `10.0.0.0/16` for up to 256
  nodes, as the whole `10.0.0.0/8` would overlap the platform's default auto-mode range; the
  service CIDR; Kube-OVN's two ranges; the node network), and
  the rollout's pod check expecting a `10.0.x.y` address.

Cilium's own pool is left as it is: changing it re-addresses every pod of a running cluster.

## Capabilities

### New Capabilities

### Modified Capabilities

No requirement changes: the specs already say "the cluster's pod CIDR" and "the primary
CNI", which stay true. The change sets `skip_specs: true`.

## Impact

- Branch: `fix/kube-ovn-pod-cidr`
- Files: `ansible/roles/kube_ovn/defaults/main.yml`, `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
- A cluster where Kube-OVN is already installed with the old default keeps it until the
  `kubeovn` step runs again; moving an installed default subnet is not covered here.

# Proposal

## Why

Cilium, as this repository deploys it, addresses pods from its own `cluster-pool` default,
`10.0.0.0/8`, and not from kubeadm's `podSubnet` (`10.244.0.0/16`). The cloud-in-k8s
platform therefore has to reserve a slice of that pool, `10.0.0.0/16`, in its
`compute.reservedRanges`. The reservation only holds because Cilium hands out its per-node
`/24`s in order, starting at the bottom of the pool, and nothing checks it. Calico and
Flannel already use `10.244.0.0/16`, which leaves Cilium as the only plugin whose pods are
addressed from somewhere else.

## What Changes

- **One pod CIDR for the whole stack.** A new variable, `global_k8s_pod_cidr`, defaults to
  `10.244.0.0/16`. It replaces the literal in kubeadm's `podSubnet`, in Calico's IP pool and
  in Cilium's `ipv4NativeRoutingCIDR`, and is passed to Flannel's chart (`podCidr`, which
  defaulted to the same value). The value is unchanged, so nothing moves on existing
  clusters. The `k8s` role, before `kubeadm init`, and the `cni` role refuse a value
  that is not an IPv4 network.
- **Cilium uses that CIDR on a fresh install.** On a new install the `cni` role sets
  `ipam.operator.clusterPoolIPv4PodCIDRList` to the pod CIDR and `clusterPoolIPv4MaskSize`
  to `24`.
- **A running pool is never changed.** Cilium's documentation forbids changing the pool's
  existing elements or its mask size on a running cluster. When Cilium is already installed,
  the role reads the pool it runs with from `cilium-config` and passes it back unchanged. If
  that pool differs from the pod CIDR, the run prints a message saying that the pool is kept
  and why. If Cilium is deployed (agents running, or a pool on record) and the pool cannot be
  read, the run fails instead of guessing. A cluster built
  before this change keeps `10.0.0.0/8` until it is rebuilt.
- **A guard on the range given to the platform, with cloud-in-k8s on.** A new
  `deploy-to-libvirt --reserved-pod-range` flag carries the `/16` given to the platform in
  its `compute.reservedRanges`; `--cloud-in-k8s` requires it with `-c cilium`, unless
  `--no-pod-range-check` turns the guard off for nodes spanning several `/16`s. After Cilium
  is ready, the `cni` role checks that every node has a CiliumNode with a pod range, and that
  every range lies inside that `/16`. A node outside the range fails the run and is named in
  the message. Without cloud-in-k8s, nothing is checked. The range is set by the operator,
  not derived from Cilium's pool: a range derived from the pool would always contain the
  nodes' ranges, and could not catch a platform told another range.
- **README.** The new flag. A section on where pods get their addresses: new clusters use
  kubeadm's pod CIDR, older ones keep `10.0.0.0/8`. The range to reserve per CNI plugin. The
  rollout gets a one-line `kubectl` check on the CiliumNode pod ranges. A note explains why
  there is no Prometheus alert: neither kube-state-metrics, without a custom-resource
  configuration, nor Cilium's metrics expose node pod ranges.
- **CHANGELOG** entries.

After the next rebuild, ai-factory and `--reserved-pod-range` both move from `10.0.0.0/16`
to `10.244.0.0/16`.

## Capabilities

### New Capabilities

- `pod-address-pool`: where pods get their addresses from, how an existing pool is
  preserved, and the guard keeping node pod ranges inside the range the cloud-in-k8s
  platform reserves.

### Modified Capabilities

## Impact

- Branch: `feat/cilium-pod-pool-pin`
- Files:
  - `deploy-to-libvirt`
  - `ansible/group_vars/all/global`, `ansible/group_vars/all/k8s`, `ansible/group_vars/leader/cni`
  - `ansible/roles/k8s/defaults/main.yml`, `ansible/roles/k8s/tasks/kubeadm.yml`,
    `ansible/roles/k8s/templates/kubeadm.conf.j2`
  - `ansible/roles/cni/defaults/main.yml`, `ansible/roles/cni/tasks/{main,cilium,flannel}.yml`,
    `ansible/roles/cni/templates/calico-custom-resources.yml.j2`
  - `ansible/roles/cni/tests/pod-pool/` (new off-cluster test)
  - `ansible/roles/kube_ovn/defaults/main.yml` (comment)
  - `README.md`, `CHANGELOG/CHANGELOG-1.5.md`
- **Clusters built before this change, with cloud-in-k8s on.** Whatever deploys them must
  add `--reserved-pod-range 10.0.0.0/16` (the range such a cluster's platform reserves), or
  `--no-pod-range-check`: without either, every `--cloud-in-k8s -c cilium` run stops at once.
  A `cni` replay passes the running pool, `10.0.0.0/8`, back to Helm explicitly. The
  rendered manifests are identical, so helm-diff finds no change and no agent or operator
  restarts. The guard checks `10.0.0.0/16`, which holds the first 256 nodes' `/24`s.
- **Not changed.** Kube-OVN's ranges and Cilium's tunnel mode and kube-proxy setting.

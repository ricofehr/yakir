# Design

## Context

The Cilium chart defaults its `cluster-pool` IPAM to `10.0.0.0/8`, one `/24` per node, and
the `cni` role never overrides it. kubeadm's `podSubnet` (`10.244.0.0/16`) is a literal in
`kubeadm.conf.j2`, and is repeated in Calico's IP pool and in Cilium's
`ipv4NativeRoutingCIDR`, which tunnel mode ignores. Cilium's documentation: do not change
the existing elements of `clusterPoolIPv4PodCIDRList` on a running cluster, and never change
`clusterPoolIPv4MaskSize`. The operator reads both from `cilium-config`, under the keys
`cluster-pool-ipv4-cidr` (a space-separated list) and `cluster-pool-ipv4-mask-size`.

## Decisions

### One variable, `global_k8s_pod_cidr`

The variable lives in `group_vars/all/global` and defaults to `10.244.0.0/16`. Two mappings
feed it to the roles: `k8s_pod_cidr` (`group_vars/all/k8s`, used by `kubeadm.conf.j2`) and
`cni_pod_cidr` (`group_vars/leader/cni`, used by Calico's template and by `cilium.yml`). Each
of the two roles gets a default of the same value. Keeping the value unchanged makes this
step a no-op on every existing cluster: kubeadm's template is only read at `kubeadm init`.

Flannel's chart gets the variable as `podCidr`, which it already defaulted to. Because every
plugin takes its pool from the variable on a fresh install, and Cilium never lets go of it,
it is asserted to be an IPv4 network from `/8` to `/24` (no leading zeros, octets up to
255, no host bits) twice: in the `k8s` role before `kubeadm init` bakes it into the
controller manager and kube-proxy, and in `cni/tasks/main.yml` for a run of that role alone.

### Read the pool in force, then decide

Before the Helm upgrade, a `k8s_info` reads the `cilium-config` ConfigMap from
`cni_cilium_namespace`. Whether Cilium runs is decided by its DaemonSet, already read for the
CNI directory ownership, or by a pool on record in the ConfigMap even without the DaemonSet
(deleted during a repair: the nodes' ranges were still cut from that pool):

- Cilium deployed: `cni_cilium_pool` is the list in `cluster-pool-ipv4-cidr`, split on spaces, and
  `cni_cilium_pool_mask` is `cluster-pool-ipv4-mask-size`. The run fails unless the list is
  non-empty, every entry looks like an IPv4 CIDR, and the mask is a number from 16 to 30.
  Falling back to the pod CIDR there would hand a running Cilium a new pool, the change
  Cilium forbids, for instance after the ConfigMap was deleted.
- Neither: `[cni_pod_cidr]` and `24`.

Both are always passed to Helm through `release_values` (`ipam.operator.clusterPoolIPv4PodCIDRList`
and `ipam.operator.clusterPoolIPv4MaskSize`). On a running cluster this repeats what Cilium
already has, so the rendered manifests are unchanged. On a first install it sets the pod CIDR.
A `debug` task, run only when the pool differs from `[cni_pod_cidr]`, prints the pool, the
pod CIDR, and that only a rebuild moves the pool.

Alternatives rejected:

- **Not passing the pool on upgrade, so Helm keeps the chart default.** This works only
  while the running pool equals the chart default. A cluster on `10.244.0.0/16` would be moved
  to the chart default by the first replay that dropped the value, which is the exact change
  Cilium forbids.
- **Failing the run when the pools differ.** That would block every `cni` replay on a cluster
  built before this change until it is rebuilt. Keeping the pool is safe, so the run goes on.
- **Appending the pod CIDR to the running list.** Allowed by Cilium, but new nodes would still
  draw from `10.0.0.0/8` first, so it buys nothing.

### The guard

The guard runs with cloud-in-k8s on (`cni_cilium_check_reserved_pod_range`, mapped from
`global_cloud_in_k8s_enabled`) and after the readiness wait. By then every agent is Ready,
which requires the operator to have given its node a range.

- **The range is the operator's, and required.** `cni_cilium_reserved_pod_range` is the `/16`
  given to the platform in its `compute.reservedRanges`, passed by `deploy-to-libvirt
  --reserved-pod-range`. The script requires it with `--cloud-in-k8s -c cilium` and checks
  that it is a `/16`; the role fails while it is empty or not a `/16`. A default derived from
  Cilium's pool was rejected: on a fresh install the pool is a `/16` and the derived range is
  the pool itself, so no node could ever be outside it, and a platform still told the old
  range would pass unnoticed. Only the value the platform was given can catch that.
  `--no-pod-range-check` replaces the flag for a cluster whose nodes span several `/16`s; it
  sets `cni_cilium_check_reserved_pod_range` to false, which an extra var does over
  `group_vars`. Both flags exist only with `--cloud-in-k8s -c cilium`, where the guard runs.
- **Nothing to compare is a failure.** The role lists CiliumNodes (`cilium.io/v2`) and Nodes,
  and fails when the CiliumNode API is not served (`api_found`), when the two name sets
  differ, or when a CiliumNode's `spec.ipam.podCIDRs` is absent, null or empty, naming those
  nodes. Otherwise an empty loop would pass.
- **Containment test.** An IPv4 pod range is inside when its first two octets match the
  reserved range's and its own prefix is `/16` or longer. IPv6 entries are ignored. The
  repository pins no `ansible.utils`, and a `/16` makes the test a comparison of octets.
  Adding a collection for a single check would outweigh it.
- **Outgrowing one `/16`.** The failure message says how out: reserve every `/16` the nodes
  use, and replace `--reserved-pod-range` with `--no-pod-range-check`.
- **Off-cluster test.** `roles/cni/tests/pod-pool/run.sh` lifts the pod CIDR check, the pool
  tasks and the guard out of the role as they are, minus their `k8s_info` calls, and runs
  them against the mocked cluster states of `cases.yml`, each with its expected outcome, as
  `roles/multus/tests/networks-policy/` does for the admission policy. It needs only
  `ansible-playbook` (PyYAML comes with Ansible).
- **No Prometheus alert.** kube-state-metrics exposes custom resources only through a
  `customResourceState` configuration, and Cilium's operator metrics give pool usage counts,
  not the ranges. The run-time assert and the README `kubectl` check cover the case. The
  README says why there is no alert.

## Risks / Trade-offs

- **Existing deployments must carry the new flag.** Every `--cloud-in-k8s -c cilium` run stops
  at once without `--reserved-pod-range` or `--no-pod-range-check`. That is the point, but
  whatever deploys such a cluster has to be updated with the merge.
- **No Helm change on a replay.** The pool values go from implicit to explicit, but the
  helm role installs helm-diff, so the module compares rendered manifests, which are identical:
  no upgrade, nothing restarts.
- **Fresh install, untested here.** The controller manager (`node.spec.podCIDR`) and the
  Cilium operator (CiliumNode) both cut `/24`s out of `10.244.0.0/16`, independently, so a
  node's two ranges may differ. Cilium's cluster-pool mode uses its own. kube-proxy stops
  masquerading pod-to-Service traffic from pods inside its `clusterCIDR`, which is normal for
  Calico and Flannel. Both are worth a look at the next rebuild.
- **Calico.** Its template now reads the variable. The value is unchanged, and Calico is not
  redeployed by this change.

## Rollout

On a cluster built before this change, after the merge: add `--reserved-pod-range 10.0.0.0/16`
to the deploy command, check that `terraform plan` shows no changes, then run the `cni` tag
alone. Expected: the pool kept message for `10.0.0.0/8`, the guard passing on `10.0.0.0/16`,
the Cilium agents not restarted (pod template generation unchanged), and `cilium-config`
unchanged.

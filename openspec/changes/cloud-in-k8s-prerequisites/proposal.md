# Proposal

## Why

The cloud-in-k8s platform serves Compute Engine networks, disks and instances out of a
Kubernetes cluster, and for that it needs things a cluster built by this repository does not
have: a second pod network (Kube-OVN behind Multus) for VPCs and Cloud NAT, CDI for disks and
images, and KubeVirt for instances. Today its chart can only run here with both backends off.
The platform's own CI proves the stack on a single-node kind cluster; this change brings the
same stack, at the same versions, to a multi-node cluster built by yakir, so that the
ai-factory repository can then deploy the chart with its backends on.

## What Changes

Everything below is **opt-in and off by default**: a cluster deployed without the new switch
is unchanged, down to the Cilium configuration.

- **Cilium shares the CNI directory.** With the switch on, Cilium is deployed with
  `cni.exclusive=false` and its agents are restarted once so the setting takes effect.
  Tunnel mode, kube-proxy and every other value stay as they are. A later run that forgets
  the switch is refused while Multus is on the cluster, instead of breaking it.
- **New role `kube_ovn`** (tag `kubeovn`): Kube-OVN v1.17.2 from the `kube-ovn-v2` chart,
  its archive pinned by checksum, in **non-primary** mode, its CNI configuration sorted after
  the primary CNI's, the managers labelled `kube-ovn/role=master`, and VPC NAT gateways
  enabled (the `ovn-vpc-nat-gw-config` ConfigMap).
- **New role `multus`** (tag `multus`): Multus v4.3.2 thick daemonset from its release
  manifest, pinned by checksum, on the image of its own release with a 512Mi memory limit,
  and with namespace isolation on a cluster without Cloud NAT. Installed first, an admission
  policy keeps the platform's project networks to the platform's own pods.
  Optionally, the **external network for Cloud NAT**: a macvlan
  NetworkAttachmentDefinition on the node NIC and the Kube-OVN Subnet that hands out its
  addresses, both created only when the operator describes that network in full.
- **New role `virtualization`** (tag `virtualization`): CDI v1.67.0 and KubeVirt v1.10.0 from
  their release manifests, pinned by checksum, KubeVirt with the `DeclarativeHotplugVolumes`
  feature gate and hardware virtualisation only (no emulation).
- **gitops role**: the ai-factory AppProject admits the `cloud-in-k8s` namespace as a
  destination when the switch is on, and the role creates it at Pod Security `baseline`. The
  platform's own repository becomes a second source of the project, so that an Application
  can take the chart straight from it. The cluster-scoped kinds the platform's chart creates
  (CRDs, ClusterRole, ClusterRoleBinding, ValidatingAdmissionPolicy and its Binding) are
  already admitted by the project, so its whitelist does not change.
- **`deploy-to-libvirt`**: `--cloud-in-k8s` turns the switch on; `--nat-external-cidr`,
  `--nat-external-gateway` and `--nat-external-exclude-ips` describe the external network,
  which must be the nodes' own network and is checked as such before anything is built.
- **README**: components, flags, a rollout procedure for a live cluster with a check after
  each step, and the revert of each step.

Nothing is removed and nothing is **BREAKING**.

## Capabilities

### New Capabilities
- `secondary-pod-networks`: the cluster can attach pods to networks other than the primary
  CNI's — the primary CNI coexisting with other CNI configurations, Kube-OVN as a non-primary
  network provider, Multus as the meta-plugin, VPC NAT gateways and their external network.
- `virtual-machine-runtime`: the cluster can import disk images into volumes and run virtual
  machines on its workers — CDI and KubeVirt, their pinned provenance and their readiness.

### Modified Capabilities
- `factory-bootstrap`: the root AppProject gains a conditional destination, the namespace of
  the cloud-in-k8s platform.
- `deploy-tooling`: `deploy-to-libvirt` gains the switch and the external network flags, and
  validates them before building anything.

## Impact

- Branch: `feat/cloud-in-k8s-prerequisites`
- New: `ansible/roles/kube_ovn/`, `ansible/roles/multus/`, `ansible/roles/virtualization/`,
  and their `ansible/group_vars/leader/` files.
- Changed: `ansible/playbook.yml`, `ansible/group_vars/all/global`,
  `ansible/group_vars/leader/{cni,gitops}`, `ansible/roles/cni/{defaults/main.yml,tasks/cilium.yml}`,
  `ansible/roles/gitops/defaults/main.yml`, `deploy-to-libvirt`, `README.md`, `CHANGELOG`.
- New upstream dependencies, all pinned by checksum and fetched at deploy time: the Kube-OVN
  chart archive, and release manifests of Multus, CDI and KubeVirt.
- On a cluster that opts in, write access to the cloud-in-k8s repository becomes as sensitive
  as write access to the ai-factory one: Argo CD syncs what its chart renders.
- On a live cluster that opts in: one rolling restart of the Cilium agents; from then on
  Multus is the first CNI plugin the container runtime calls for every new pod. Running pods
  are not restarted by any step.
- Not covered: the Vagrant path (`./up`) gets no flag; the platform's chart itself is
  deployed by the ai-factory repository, in a change of its own.

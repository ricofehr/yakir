# Design

## Context

See `proposal.md` for the motivation. What shapes the approach:

- The reference is the cloud-in-k8s repository at `a8310cb`: the `network` and `instances` jobs
  of `.github/workflows/ci.yml` give the versions, the checksums and the apply/wait order;
  `test/e2e/network/kube-ovn-values.yaml` gives the Kube-OVN values.
- That CI proves the stack on a **single-node kind cluster whose primary CNI is kindnet**. The
  target here is a multi-node kubeadm cluster on cri-o with **Cilium** (VXLAN tunnel,
  kube-proxy kept). Kube-OVN next to Cilium is not proven anywhere we can point to.
- `ansible/roles/cni/tasks/cilium.yml` deploys the Cilium chart with two values and nothing
  else, so the chart default `cni.exclusive=true` is in force: the agent renames every other
  file of `/etc/cni/net.d` to `*.cilium_bak`. Multus and Kube-OVN cannot live there until
  that is off.
- A Helm upgrade that only changes the Cilium ConfigMap does not restart the agents (the
  chart's `rollOutCiliumPods` is off), and the agent reads `cni-exclusive` at start.
- The `crio` role already removes cri-o's own bridge and loopback configurations from
  `/etc/cni/net.d`, so Cilium's `05-cilium.conflist` is the only file there today.
- The root AppProject (`ansible/roles/gitops`) whitelists cluster kinds by kind, and
  `gitops_project_cluster_resources` already holds every cluster-scoped kind the platform's
  chart renders (CustomResourceDefinition, ClusterRole, ClusterRoleBinding,
  ValidatingAdmissionPolicy, ValidatingAdmissionPolicyBinding). The chart renders no Secret
  and no DaemonSet, the two namespaced kinds the project denies.
- The cluster-wide `localhost-apparmor-profiles` admission policy exempts `kube-system`, where
  Kube-OVN, Multus and the NAT gateways run. CDI and KubeVirt pods do not select Localhost
  AppArmor profiles.
- Optional stacks in this repository follow one pattern: a `global_*` switch in
  `group_vars/all/global`, a `when:` on the role in `playbook.yml`, per-role variables mapped
  in `group_vars/leader/<role>` (see tracing).
- The cluster has no VolumeSnapshot CRDs. CDI works without them (it clones through pods).

## Goals / Non-Goals

**Goals:**
- One switch, off by default, with no effect on a cluster that does not set it.
- Each step runnable on its own on a live cluster, in an order where every step can be
  checked before the next, and reverted on its own.
- The same versions, checksums and ordering as the platform's CI, minus what CI only does
  because its node is small or has no KVM.
- No address, host name or interface of any particular site in the repository.

**Non-Goals:**
- Deploying the platform's chart, its namespace content or its values: that is the
  ai-factory repository's change.
- A Vagrant (`./up`) flag. The variables work there if set by hand; nested virtualisation in
  those VMs is not something this change sets up or tests.
- Proving Kube-OVN next to Calico or Flannel. The Cilium setting is only touched for Cilium;
  the other roles do not check which CNI plugin is in use.
- VolumeSnapshot CRDs, a snapshot controller, or any CDI tuning.
- Kube-OVN as a primary CNI, or replacing kube-proxy.

## Decisions

### 1. One switch: `global_cloud_in_k8s_enabled`

`group_vars/all/global` gains `global_cloud_in_k8s_enabled: false`. It gates the three new roles
in `playbook.yml` (`when: global_cloud_in_k8s_enabled | bool`), and is mapped to
`cni_cilium_exclusive` (its negation) and `gitops_cloud_in_k8s_enabled` in
`group_vars/leader/{cni,gitops}`. Role defaults keep today's behaviour
(`cni_cilium_exclusive: true`, `gitops_cloud_in_k8s_enabled: false`).

*Why not one switch per role:* the pieces are only useful together and have a strict order;
four booleans would allow combinations nobody tested (Multus fronting pods with Cilium still
exclusive is a broken cluster). The step-by-step rollout is done with tags, not switches.
*Why `| bool` everywhere:* `deploy-to-libvirt` passes the value as `-e key=true`, a string.

### 2. Three roles, in the leader play, after `cni` and before `gitops`

```
cni → csi → … → kube_ovn → multus → virtualization → … → gitops
tags: kubeovn    multus     virtualization           (each also "cluster")
```

They are placed after `csi` and the platform roles, just before `bench`/`gitops`: CDI needs
the default StorageClass, and nothing earlier depends on them.

- `kube_ovn`: label the managers, pinned chart, Helm release (NAT gateways on), readiness wait.
- `multus`: manifest, readiness wait, then `external_network.yml` (attachment + Subnet).
- `virtualization`: CDI then KubeVirt.

*Why the external network lives in `multus`:* the NetworkAttachmentDefinition kind only
exists once Multus is installed, and CI applies the attachment and its Subnet together after
Multus. The Subnet is the address pool of that attachment, so the two travel together. A
fourth role for two resources was the alternative; it buys nothing.
*Why CDI and KubeVirt share a role:* CI installs them as one step with interleaved waits, and
on a live cluster they are checked and reverted together.

### 3. Cilium: flip the value, restart the agents against a record of what they run

`cilium.yml` adds `cni.exclusive={{ cni_cilium_exclusive }}` to the release's values. The
value the agents were started with is recorded by the role as an annotation on the agent
DaemonSet's pod template (`yakir.io/cni-exclusive`). After the Helm task, when that record
(absent means the chart default, exclusive) differs from the wanted value, the role patches
the annotation, which is itself what rolls the agents, and waits for the rollout. Helm's
three-way merge keeps an annotation it does not manage.

*Why not compare with the ConfigMap:* Helm updates the ConfigMap before the agents restart,
so a run cut short between the two would find nothing to do on the next one and leave the
agents exclusive for good, under a ConfigMap that says otherwise.
*Alternative, `rollOutCiliumPods=true`:* the chart then restarts agents on any ConfigMap
change. Rejected: turning it on changes the pod template, which would roll the agents once
on every cluster at its next `cni` run, including those that never opt in.
*Alternative, always restart:* not idempotent.

A cluster built with the switch on gets one extra agent rollout at build time, when the
record is first written. A cluster that never opts in is never patched.

Before any of it, a run that wants Cilium exclusive looks for the Multus daemon and fails if
it is there: forgetting the switch on an opted-in cluster would otherwise make the agents
rename Multus' and Kube-OVN's configurations away at their next start. The way back is
therefore explicit: remove Multus first, then run without the switch.

### 4. Kube-OVN from its pinned chart archive, with only the values that matter

The `kube-ovn-v2` chart at `v1.17.2` is published in the project's Helm repository. The role
does not add that repository: it downloads the chart archive with a SHA-256 checksum and
installs the release from the local file. A Helm repository can republish a version, and
this chart runs privileged with host networking on every node, managers included; the other
charts of this repository are pinned by version only, and this one is held to the standard of
the release manifests below. Release `kube-ovn` in `kube-system`, values:

```yaml
masterNodesLabels: {kube-ovn/role: master}   # the label the role puts on the managers
cni:
  nonPrimaryCNI: true
  configPriority: "90"   # sorts after 05-cilium.conflist
features:
  enableNatGateways: true   # renders ovn-vpc-nat-gw-config, enable-vpc-nat-gw "true"
```

The NAT gateway ConfigMap is the chart's own. CI also applies it by hand; here the chart
value is stated instead, since declaring the object a second time from the role would
re-declare one Helm owns and deletes on uninstall.

CI's values file also trims CPU requests; its own header says that is for a single small node
and not a recommendation, so they are **not** copied: chart defaults apply. Pod, join and
service CIDRs stay at the chart defaults (`10.16.0.0/16`, `100.64.0.0/16`, `10.96.0.0/12`);
the last one matches kubeadm's default used here, the first two are exposed as role defaults
so a site where they collide with a real network can move them.

Readiness is Helm's own `wait` on install or upgrade, as in CI, followed on every run by a
`kubectl wait pod` on the chart's common label with the terminal-phase field selector: Helm
does not wait when it has nothing to upgrade, and a replay must not report a broken Kube-OVN
as fine before Multus is built on it.

Managers are labelled with `kubernetes.core.k8s` (`state: patched`) over
`global_k8s_managers`, before the release: the chart schedules OVN central on that label and
`--wait` would otherwise never finish. The kernel module is loaded by Kube-OVN's own pods.

### 5. Multus: pinned manifest, transformed in memory, asserted

The role fetches `deployments/multus-daemonset-thick.yml` at tag `v4.3.2` into memory and
checks its SHA-256 before using it (a tag can be moved, hence the pin,
which CI does not have). The role then replaces the floating `snapshot-thick` image tag by
`v4.3.2-thick` and the `50Mi` memory limit by `512Mi`, **asserts** the result, and applies it.

Namespace isolation, off upstream, is added to the daemon configuration **only when no
external network is configured**. It is not compatible with Cloud NAT: a NAT gateway pod runs
in Kube-OVN's namespace and attaches to the subnetwork of a project, a cross-namespace
attachment isolation refuses, and `globalNamespaces` cannot list namespaces created at
runtime (cloud-in-k8s `docs/install.md`, "Hardening"). A first version of this change turned
it on unconditionally, which would have left every NAT gateway unable to start. With Cloud
NAT, decision 10's admission policy closes the same gap. The daemon reads its configuration
once, at start, so the isolation setting is also written on the daemonset's pod template
(`yakir.io/namespace-isolation`): adding an external network to a running cluster rolls the
daemons instead of leaving them isolated under a ConfigMap that says otherwise. The checksum is computed during implementation and
recorded in the role's `vars/`.

Multus generates `00-multus.conf` from the lexically first configuration it finds, which is
Cilium's; Kube-OVN's sorts at `90`.

### 6. External network: operator values only, validated in the role

Variables (role defaults, all empty): `multus_external_cidr`, `multus_external_gateway`,
`multus_external_exclude_ips` (comma-separated), `multus_external_interface`. Nothing is
created while all are empty; an `assert` at the start of the role refuses some without the
others and names the empty ones. Excluded ranges are mandatory: without them Kube-OVN would
hand out every address of the nodes' network but the gateway. The resources
mirror CI's: macvlan bridge-mode attachment without IPAM, Subnet with
`provider: ovn-vpc-external-network.kube-system`. The name is Kube-OVN's conventional one and
what the platform's `networkBackend.externalSubnet` will be set to.

The interface is not a new flag: `deploy-to-libvirt` already knows it (`VM_ETH`, which it
passes to keepalived) and passes the same value.

### 7. CDI and KubeVirt: CI's order, with the feature gate merged before apply

Order: fetch the four manifests into memory and check their checksums (from CI) → apply CDI operator → wait
for the `cdis` CRD → apply CDI CR → server-side apply KubeVirt operator (its CRD is too large
for client-side apply's annotation) → wait for the `kubevirts` CRD → apply KubeVirt CR → wait
for both to be Available → assert a node reports `devices.kubevirt.io/kvm`.

CI applies the upstream KubeVirt CR and then patches it. Replayed from Ansible, that would
re-apply the upstream CR (dropping the gate) and patch it again on every run: never
idempotent, and a window without the gate. Instead the role loads the upstream CR, merges
`spec.configuration.developerConfiguration.featureGates: [DeclarativeHotplugVolumes]` into
it, and applies the result once.

Left out on purpose, as CI-only: `useEmulation`, `infra.replicas: 1`, the CDI
`podResourceRequirements` trim, the Multus CPU request trim, scaling CoreDNS.

### 8. AppProject: one conditional namespace, nothing else

`gitops_project_namespaces` appends `gitops_cloud_in_k8s_namespace` (`cloud-in-k8s`) when
`gitops_cloud_in_k8s_enabled` is true. That list feeds both the destinations and the
by-name Namespace whitelist. The role also creates the namespace, at Pod Security `baseline`
like the factory's own: left to Argo CD it would have no level at all, on a cluster that
sets no default. It is not added to `gitops_app_namespaces`, which would create it on every
cluster. The template is untouched.

`gitops_project_source_repos` is the ai-factory repository plus, with the switch on,
`https://github.com/ricofehr/cloud-in-k8s.git`; the template loops over it. Argo CD compares
source urls as plain strings, so the form is fixed. The repository is public, so no
repository secret is needed, and the chart version is pinned in ai-factory by the
Application's `targetRevision`. *Alternative, a wrapper chart in ai-factory with a Helm
dependency:* rejected, Argo CD does not check dependency repositories against `sourceRepos`,
so it would cross the project's boundary unseen. The cost is stated in the role's comment:
whoever can write to that repository can have Argo CD apply what its chart renders, within
the project's destinations and cluster-resource whitelist.

The `cloud-<project>` namespaces are created by the platform's controller with its own
ClusterRole, outside Argo CD: the project gains no wildcard.

### 9. `deploy-to-libvirt`: one array, checks next to the existing ones

A `CLOUD_PARAMS` array like `GITOPS_PARAMS`, filled from `--cloud-in-k8s` and the three
`--nat-external-*` flags, checked in the block that already validates addresses, before
terraform. Excluded ranges travel as one comma-separated string and the role splits it; the
string is matched whole, so nothing after a newline reaches `ansible-playbook` as extra
variables. The checks are numeric, not only of shape: octets and prefix in range, gateway
and excluded ranges inside the CIDR, and the CIDR containing the control-plane address and
every node address, since the external network is by construction the one the nodes are on.

### 10. An admission policy keeps project networks to the platform's pods

Multus hands a pod any attachment it names, and Kube-OVN firewalls a pod only through the
annotations it carries. The `multus` role installs the ValidatingAdmissionPolicy
`cloud-in-k8s-networks` (binding `Deny`, `failurePolicy: Fail`), as the platform's install
guide recommends, **before** deploying Multus. On pod CREATE and UPDATE, outside the
platform, it refuses:

- `v1.multus-cni.io/default-network`, outright: Multus resolves a bare name there in its own
  namespace, `kube-system`, so it could make the external network a pod's only network;
- a `k8s.v1.cni.cncf.io/networks` value that is not a list of bare names (own namespace),
  and in Kube-OVN's namespace any value, since a bare name there is one of its networks;
- any annotation ending in `ovn.kubernetes.io/` + `port_security`, `security_groups`,
  `logical_switch`, `ip_address`, `mac_address` or `ip_pool`: the first two decide a pod's
  firewalling, the others pick its subnet and address whatever attachment it came through
  (Kube-OVN does not check a named subnet against the attachment's provider).

The networks annotation is matched against an allowlist, not parsed for bad namespaces.
Multus decodes its JSON form with Go's `encoding/json`, which matches keys in any case and
decodes `\u` escapes, and it trims the namespace of `ns /name` items; a first version that
looked for `cloud-*` and `kube-system` in the text was bypassed all three ways. Nothing
outside the platform attaches across namespaces today; one that must later will need an
exemption here.

Exempt, by match conditions: pods of `cloud-*` namespaces (the platform's, its projects' and
their KubeVirt launchers) and `vpc-nat-gw-*` pods of Kube-OVN's namespace (StatefulSet pods,
named at admission; whoever can create pods in `kube-system` is already privileged).

It lives in the `multus` role, not `gitops`: the guard must exist wherever and whenever
Multus does, including a cluster deployed without `--gitops-repo`, and before isolation is
turned off. An expression that errors at runtime would refuse pods cluster-wide, so the
policy ships with an off-cluster check, `ansible/roles/multus/tests/networks-policy/run.sh`:
it renders the template with the role's variables and evaluates it with cel-go, the library
the API server uses, against the pods of `cases.yaml` (plain, every refused form and known
bypass, each exemption, a pod with no name yet). Its inputs are untyped, so the API server's
own type checking stays a rollout check. Nothing in CI runs it yet: the repository's only
workflow is ansible-lint.

## Risks / Trade-offs

- **[Main risk] Kube-OVN next to Cilium is unproven.** CI proves it next to kindnet only.
  Known places it could bite: Kube-OVN adds an `ovn0` interface, routes and iptables/ipset
  rules on every node, which Cilium's device detection or kube-proxy's rules could interact
  with; both watch Services and NetworkPolicies (each should only act for its own pods); two
  overlays (VXLAN and Geneve) share the node MTU. → Mitigation: Kube-OVN is its own step,
  with checks before Multus goes in (Cilium status healthy on every node, a new plain pod
  gets a pod-CIDR address, DNS and a Service resolve from it, Argo CD apps Healthy), and its
  own revert. Until Multus is installed, Kube-OVN's configuration at priority 90 is never
  selected by cri-o, so a broken Kube-OVN cannot break pod creation.
- **A cluster-wide admission policy on pods.** `cloud-in-k8s-networks` sees every pod
  creation outside the platform's namespaces, with `failurePolicy: Fail`. → Expressions
  evaluated off-cluster; the rollout checks its status for type-checking warnings and
  creates a plain pod right after the `gitops` step; deleting the binding disarms it.
- **Multus becomes a single point for pod creation on each node.** If its daemon is down on a
  node, new pods there fail to start. → 512Mi limit (the upstream 50Mi is known to OOM),
  readiness wait, documented revert (delete the daemonset, remove `00-multus.conf` from each
  node).
- **A later run without the switch.** On an opted-in cluster it would make Cilium exclusive
  again and drop the AppProject destination. → The `cni` step refuses to run that way while
  Multus is deployed (decision 3); the README says the flag belongs in whatever wrapper the
  operator uses. A run limited to `gitops` without the switch is not refused and does drop
  the destination until the next run with it.
- **Agent restart on a live cluster.** Rolling, datapath kept, running pods untouched; pods
  created on a node during its agent's restart wait for it. → Called out in the rollout note;
  done as the first, separately verified step.
- **OVN central on the managers.** Three more raft members and the controller land on the
  control-plane nodes, at chart-default requests. → Stated in the README; requests are chart
  values an operator can lower.
- **macvlan needs the hypervisor to pass several MACs per VM NIC.** A plain Linux bridge
  does; MAC filtering would silently drop NAT gateway traffic. → Documented as a requirement
  of the external network, which stays optional.
- **Excluded ranges are the operator's responsibility.** A NAT gateway address that collides
  with a host on the external network is an address conflict there. → The README explains
  that everything not excluded is handed out, with a documentation-range example.
- **Upstream manifests fetched at deploy time.** A deleted release breaks new deployments.
  → Same trade-off as the existing `mc` download; checksums make the failure loud, not wrong.
- **No automated test of the roles.** The repository has no cluster test harness; lint and
  syntax are the gate, and the first real run is the rollout. → Hence the step-by-step
  procedure below.

## Migration Plan

Nothing is applied to any cluster before the pull request is merged. Rollout on a live
cluster, one tagged run per step, each from an unchanged terraform plan, with the switch (and
the external network flags) on **every** run from now on:

| Step | Tags | Check before going on |
|---|---|---|
| 1 | `cni` | Cilium ConfigMap says `cni-exclusive: "false"` and the agents' pod template carries `yakir.io/cni-exclusive: "false"`; agent daemonset fully rolled out; `cilium-dbg status` OK on every agent; a new test pod gets an address, resolves DNS and reaches a Service; Argo CD apps Healthy |
| 2 | `kubeovn` | Kube-OVN pods Ready; `ovn-default` and `join` Subnets exist; `/etc/cni/net.d` lists Cilium's file before Kube-OVN's; the step 1 checks again |
| 3 | `multus` | the networks policy reports no type-checking warning, admits a plain pod and refuses one naming a `cloud-*` attachment (server-side dry run); daemonset rolled out; `00-multus.conf` on every node; a new test pod is Ready with a pod-CIDR address and a network status naming Cilium; attachment and Subnet exist if requested; step 1 checks again |
| 4 | `virtualization` | `cdi` and `kubevirt` Available; workers report allocatable `devices.kubevirt.io/kvm` |
| 5 | `gitops` | AppProject lists `cloud-in-k8s`; Argo CD apps Healthy |

Revert, in reverse order, each step on its own:

- 5: rerun `gitops` without the switch.
- 4: delete the `KubeVirt` resource, wait, delete its operator manifest; same for CDI.
- 3: delete the external Subnet and attachment, delete the Multus manifest, remove
  `/etc/cni/net.d/00-multus.conf` on every node.
- 2: `helm uninstall kube-ovn`, run Kube-OVN's documented
  node cleanup (its CNI file, `ovn0`, its state directories), remove the manager label.
- 1: rerun `cni` without the switch (agents restart, exclusive again). Only after 3 and 2.

The README carries this procedure with the exact commands.

## Open Questions

- The exact commands of Kube-OVN's node cleanup for v1.17.2 and whether Multus removes its
  own configuration when its daemonset is deleted: to be confirmed against upstream
  documentation while writing the README revert section. Neither changes the roles.

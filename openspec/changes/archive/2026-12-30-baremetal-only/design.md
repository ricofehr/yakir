# Design

## Context

One switch, `global_baremetal` (passed `true` by `deploy-to-baremetal`), selects the bare-metal
value of about fifteen group_vars. Roles never test the switch itself: they branch on the
derived variables. The VM paths also feed three sizings, keepalived and Rook. The live
cluster is a single bare-metal node built with the default `large` sizing (namespaces
`kube-monitoring`, `kube-logcollect` and `kube-tracing` exist, and the operator wrapper
passes no `--sizing`). Its replay is the reference: this change must leave it untouched.

## Goals / Non-Goals

**Goals:**
- Only the bare-metal path is left, and every value the live node gets today is kept.
- A full replay on the live node reports no new change.
- Multi-node support stays, since it is the target: managers and workers come from the
  inventory, the join path stays, and the hardening keeps applying to every node.
- Docs, specs, agent tooling and CI describe only what exists.

**Non-Goals:**
- Adding nodes, `nodes.yml` or `--add-node` (MR 4).
- Port 80 filtering (MR 3).
- New storage classes (MR 5).
- Folding `deploy-lib.sh` into `deploy-to-baremetal`. It stays a sourced library, because its
  pure functions are easier to read apart.

## Decisions

### 1. Remove derived variables that only gated dead code; keep tunables as role defaults

| Variable | Fate |
|---|---|
| `base_shared_host` | Removed with `base/tasks/user.yml` and the timezone, hostname and two ssh_config tasks it skipped. `base_timezone` and the already-unused `base_layout` / `base_firstboot_creates_path` go with it. |
| `linux_hardening_profile` | Removed. The `baremetal` behaviour is unconditional. `grub2.yml`, the `Update grub` handler and the `grub_default`, `ssh_config` and `sshd_config` templates are deleted. In `vars/main.yml`, every `[vm]`-only entry goes and the `profiles` keys are dropped. Entries that today apply to `baremetal` are kept with their current values, including the `rp_filter: 2` entries and not the `1` ones. The `selectattr('profiles', …)` filters go. |
| `k8s_kubeproxy_enabled` | Removed with `kubeproxy.yml`, its import and the `kubeproxy` tag. |
| `k8s_shared_host` | Removed. Only the control-plane line of `local_hosts_file.yml` stays. |
| `csi_plugin` | Removed. `csi/tasks/main.yml` imports `local_path.yml` only, and the Rook files and variables are deleted. |
| `k8s_system_reserved`, `k8s_eviction_hard`, `k8s_max_pods`, `k8s_nodeport_addresses` | Kept as `k8s` role defaults, set to today's bare-metal values (`k8s_baremetal_eviction_hard` folds into `k8s_eviction_hard`). The group_vars lines go. The template's `{% if %}` guards stay, so an operator can still blank a value. |
| `k8s_controlplane_schedulable` | Kept in group_vars as `global_k8s_nodes \| length == 0`, so a cluster without workers schedules on its control plane, and a second node turns it off. |
| `cni_cilium_operator_replicas` | Kept in group_vars as `1` when the cluster has a single node (managers + nodes), `2` otherwise. Today's value is 1. |
| `haproxy_ip`, `haproxy_bind_address` | `haproxy_ip` defaults to `127.0.0.1`. `haproxy_bind_address` stays in group_vars as `global_controlplane_endpoint_ip`. The unused `haproxy_eth` goes. |
| `global_storage_class`, `*_storage_class` | `global_storage_class: local-path`. Role defaults change from `rook-ceph-block` to `local-path`. |
| `virtualization_storage_profile` | Role default holds today's local-path profile, byte for byte, because the adoption check compares it with the live StorageProfile status. The RBD profile is deleted. |
| `global_tracing_enabled`, `*_tracing_enabled`, `global_cluster_sizing` | Removed, and the tracing branches become unconditional (`true` today). |
| `*_persistence_disk` | Inlined as a YAML boolean `true` where it reaches Helm. A string would change the release values. |

*Alternative considered:* set every derived variable to its literal bare-metal value in
group_vars and leave the roles untouched. That is smaller, but it keeps dead branches that
nothing can exercise, which the user explicitly asked to clean.

### 1b. SSH access stays exactly as it is

The bare-metal SSH hardening is one drop-in (`sshd_config.d/10-yakir.conf`). It refuses root and
password logins and pins ciphers and MACs. It never names users, addresses or ports, and no role
touches the SSH port's firewall rules, which are the host owner's. The drop-in template and its
task stay byte-identical, so key logins from the operator's machines and the VPN keep working.
Only the `vm` branch's full `sshd_config`, with its `AllowUsers {{ ansible_user }}`, goes away.
A new host-hardening requirement guards this, and the live replay checks `sshd -T` and the SSH
ufw rules against the reference read before the change.

### 2. Topology from inventory groups, not a generated vars file

`group_vars/all/topology` builds `global_k8s_managers` and `global_k8s_nodes` (lists of
`{name, ip}`) from `groups['managers']` and `groups['nodes']`, with `ansible_host` as the
address. `global_man01_*` keep reading the first manager. The generated
`ansible/sizing_vars.yml` symlink, the `sizing_vars/` folder and the three `vars_files`
entries go. Precedence drops from play vars to `group_vars/all`; nothing else defines these
names, so the values are unchanged. They also become visible in play 1, which nothing there
reads. `deploy-to-baremetal` keeps writing the same inventory (one host in `man01`, `leader`,
`managers`, an empty `nodes`). The ingress address, its port preflight and firewall rules
(`baremetal_host_ingress_holder`) and HAProxy are limited to the first manager, so only one
host answers on that address. MR 4 puts more hosts in the groups and re-taints the control
plane once workers exist.

### 3. Monitoring, log collection and tracing are part of the base install

The playbook guards on `global_cluster_sizing` go. `monitoring` and `logcollect` always
run, and `tracing` always runs. `deploy-to-baremetal --sizing` is removed and the script
rejects it as an unknown option. The `--gpu`/`small` refusal goes with it.

### 4. Tooling follows the code

- CI `lint`: shellcheck runs `-x deploy-to-baremetal deploy-lib.sh .claude/scripts/base-ref`.
  The `up` line and the Terraform/TFLint steps go.
- Dependabot loses the terraform entry.
- The Claude hooks lint `deploy-to-baremetal` instead of `up` / `deploy-to-libvirt`, which
  closes the gap where the bare-metal script was never linted by them. Their Terraform
  branches go.
- `.claude/settings.json` keeps `./deploy-to-baremetal` denied and drops the Vagrant,
  libvirt and Terraform rules.
- `post-impl-check` loses its Terraform row.

### 5. Verifying "no change" offline, then live

The kubeadm templates (`kubeadm.conf.j2`, `kubeadm-join.conf.j2`), `haproxy.cfg.j2`, the
hardening sysctl/PAM lists and the Helm values of `monitoring`, `logcollect`, `tracing`,
`ingress`, `gitops` and `virtualization` are rendered with the live inventory's variable set
(documentation addresses) before and after the change, and compared. The kubeadm settings are
read only at `kubeadm init`, so a mistake there would only show on a rebuild. The final proof
is the post-merge replay with the owner's go.

## Risks / Trade-offs

- [A hardening entry removed with the wrong profile flips a sysctl or a PAM rule] → Diff the
  rendered list of sysctls and PAM rules that apply to `baremetal` before and after. The
  lists must be identical.
- [A Helm value changes type (bool vs string) and the release is upgraded] → Render the
  values dicts before and after, compare them as JSON, and check `helm diff` in the live
  replay.
- [Someone still runs a VM cluster from an older checkout] → v1.24.0 stays tagged with the
  VM paths. The release notes say so.
- [`--sizing` passed by an old wrapper] → Rejected as an unknown option before anything runs.
  The live wrapper does not pass it.

## Migration Plan

1. Merge with the title `feat!: bare metal only …`. The release workflow tags `v2.0.0`.
2. On the bare-metal host: fast-forward the checkout, then run the full replay with the
   owner's go. Expect no change beyond the tasks that change on every replay.
3. Rollback: check out `v1.24.0` and replay. Nothing on the host or in the cluster is removed
   by this change, so there is nothing to restore.

## Open Questions

None.

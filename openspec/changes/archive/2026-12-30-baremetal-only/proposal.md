# Proposal

## Why

Yakir now runs on bare metal only. Nobody can test the Vagrant and libvirt paths anymore, yet
they keep a second value behind every bare-metal setting (`global_baremetal`) and carry
keepalived, Rook-Ceph, Terraform and three sizings. This dead weight has to go before
multi-node bare metal (a worker-only second server) and new storage classes land. Removing
whole deployment paths is a breaking change, released as **v2.0.0**.

## What Changes

- **BREAKING** Remove the Vagrant path: `up`, `vagrantfiles/`, `ansible/inventories/`.
- **BREAKING** Remove the libvirt path: `deploy-to-libvirt`, `tf/`, `.tflint.hcl`, plus the
  Terraform parts of CI, Dependabot, the agent hooks and settings, the `post-impl-check`
  skill and the `terraform-ic` agents (all three harness formats).
- **BREAKING** Remove the small/medium/large sizings, `global_cluster_sizing` and
  `deploy-to-baremetal --sizing`. Monitoring, log collection and tracing (today's default
  `large` set) are always deployed. The per-role tracing switches and
  `global_tracing_enabled` go, and their tracing branches become unconditional.
- **BREAKING** Remove the `keepalived` role and Rook-Ceph (the `csi` rook plugin, its
  templates, the Rook/Ceph versions and the `rook-ceph-*` storage-class defaults). local-path
  becomes the only CSI and every role defaults to it. The in-cluster object store goes with
  Rook; Velero's external S3 is unaffected.
- Collapse `global_baremetal`. Each derived variable keeps its bare-metal value only:
  - tunables stay as role defaults set to today's values: max pods 250, system reserved,
    hard eviction, NodePorts on the loopback, HAProxy on 127.0.0.1 bound to the host
    address, the local-path CDI profile;
  - dead VM branches are deleted: the `vm` hardening profile with its grub/`net.ifnames`
    reboot and full `ssh`/`sshd_config` templates, the image-user creation and timezone,
    hostname and ssh_config edits in `base`, the `kubectl proxy` service, the 127.0.0.1 and
    per-node `/etc/hosts` lines.
- The bare-metal hardening stays the only hardening and keeps every rule it applies today.
- Keep multi-node support: at least two nodes is the target. The kubeadm join of extra
  managers and workers, the worker play and `group_vars/nodes` stay. The topology now comes
  from the inventory groups `managers` and `nodes` in `group_vars/all`, replacing the
  generated `sizing_vars.yml` symlink and the play `vars_files`. The control plane stays
  schedulable while the cluster has no worker. The Cilium operator runs one replica on a
  single node and two once the cluster has a second node.
- Delete the `plans/` folder (VM-era notes) and every README, CLAUDE.md and agent-doc passage
  about Vagrant, libvirt, Terraform, sizings, keepalived and Rook. That includes "Moving off
  a libvirt cluster", which stays available in git history.
- The PR is titled `feat!:` and ships release notes in `CHANGELOG/unreleased.md`, so the
  release workflow tags it `v2.0.0`.

Not in this change: port 80 filtering (MR 3), adding nodes through `nodes.yml` /
`--add-node` (MR 4), NFS and Garage storage classes (MR 5).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `baremetal-deployment`:
  - the deploy script stands alone, with no sizing;
  - the VM-path, sizing and Rook requirements go;
  - the inotify, node-address and Cilium-operator requirements drop their VM wording;
  - the operator replica count follows the node count.
- `deploy-tooling`: every requirement moves from `deploy-to-libvirt`/terraform to
  `deploy-to-baremetal`, checked before Ansible runs.
- `host-hardening`:
  - the `vm` profile and its default go;
  - bare-metal hardening is the only hardening;
  - the kernel and PAM scenarios lose their VM references.
- `gpu-devices`: the sizing and libvirt scenarios go.
- `pod-address-pool`: the operator input and the guard are described for
  `deploy-to-baremetal`.
- `factory-bootstrap`:
  - "Retired credentials" names `deploy-to-baremetal`;
  - "The API proxy is not on the network" goes, since no proxy runs anymore.
- `distributed-tracing`: tracing is always deployed, with no sizing gate.
- `telemetry-correlation`: no sizing gate; "Correlation settings follow the sizing gate" goes.
- `virtual-machine-runtime`: the default CDI profile is the local-path one.
- `cluster-monitoring`: the Grafana fresh-volume scenario names local-path only.
- `agent-tooling`: no `terraform-ic` agent, no Terraform Dependabot entry and no Terraform
  lint scenarios.
- `object-storage`: its only requirement (the Rook bucket StorageClass) is removed.

## Impact

- Branch: `feat/baremetal-only`.
- Deleted:
  - `up`, `vagrantfiles/`, `deploy-to-libvirt`, `tf/`, `.tflint.hcl`, `ansible/inventories/`;
  - `ansible/sizing_vars/` (the bare-metal topology moves to `group_vars/all`);
  - `ansible/roles/keepalived/`, `group_vars/managers/keepalived`;
  - the csi Rook tasks and templates, `linux_hardening` `grub2.yml`, its `grub_default`,
    `ssh_config` and `sshd_config` templates, `base` `user.yml`, `k8s` `kubeproxy.yml`;
  - the `terraform-ic` agents, `plans/`.
- Edited:
  - `ansible/playbook.yml`, `group_vars/**`, the defaults/tasks/templates of `base`, `k8s`,
    `linux_hardening`, `csi`, `cni`, `haproxy`, `monitoring`, `logcollect`, `tracing`,
    `ingress`, `gitops` and `virtualization`;
  - `deploy-to-baremetal`, `deploy-lib.sh` header;
  - `.github/workflows/lint.yml`, `.github/dependabot.yml`, `.gitignore`,
    `.claude/settings.json`, `.claude/hooks/*`, `.agents/skills/post-impl-check`;
  - `README.md`, `CLAUDE.md`, `CHANGELOG/unreleased.md`.
- Live cluster: after merge, a full `deploy-yakir` replay on the bare-metal host must report no
  change except the tasks already known to change on every replay. It runs only with the
  owner's go. The operator wrapper passes no `--sizing`, so no flag change is needed there.
- Release: `v2.0.0`.

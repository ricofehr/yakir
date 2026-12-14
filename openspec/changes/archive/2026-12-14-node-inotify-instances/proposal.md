# Proposal

## Why

Every container whose processes run as root shares the node's per-user inotify instance budget,
`fs.inotify.max_user_instances`, 128 by default on Ubuntu. On the bare-metal node, where every pod
of the cluster runs, root already holds more than that: after a rolling restart of the workloads,
KubeVirt's `virt-handler` crash-looped on "Failed to create an inotify watcher: too many open
files" until the limit was raised by hand. A reboot would bring the default back.

## What Changes

- **`k8s` role, prerequisites**: `fs.inotify.max_user_instances` set to `k8s_inotify_max_user_instances`
  (default 8192) on every node, persisted in `/etc/sysctl.d/60-yakir-inotify.conf` and applied at once, under its own
  `inotify` tag as well, so a live cluster takes it without a control-plane replay.
- **README**: the bare-metal notes name the new host setting.
- **CHANGELOG**.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement that the node has room for the inotify watchers of
  its pods.

## Impact

- Branch: `fix/node-inotify-instances`.
- Files: `ansible/roles/k8s/{defaults/main.yml,tasks/prerequisites.yml}`, `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
- VM clusters get the same limit; nothing restarts.

## Why

The v2.0.0 replay on the bare-metal host stopped twice before changing anything, both times on
a state the playbook would have fixed itself a few roles later:

1. The Kubernetes repository's signing key had expired in the host's keyring. Upstream already
   served the same key with a later expiry, and the `k8s` role rebuilds the keyring from it, but
   that role runs in the second play, while `base` and `crio` update the apt cache before it.
2. After a reboot, `br_netfilter` was not loaded: `crio` and `k8s` load it with a one-off
   `modprobe`, never persisted, while its `net.bridge.*` sysctls sit in `/etc/sysctl.conf`. The
   first sysctl task that reloads that file (`base`'s swappiness) failed.

## What Changes

- New role `host_prerequisites`, in the first play right after `internal_repos` and before
  `base`. Before any apt cache update or sysctl reload, it:
  - loads `br_netfilter`, now and at every boot (`/etc/modules-load.d`);
  - rebuilds the cri-o, Kubernetes and Helm keyrings from the keys upstream serves, with the
    existing pinned-fingerprint checks (Helm on the managers only, as today).
- `crio`, `k8s` and `helm` move their keyring step into their own `tasks/apt_keyring.yml`, which
  both their main tasks and the new role include, so the URL, path and pinned fingerprint stay in
  that role's defaults only.
- The `br_netfilter` load of `k8s` becomes persistent too; `host_prerequisites` installs `gnupg` (no cache update) first, since `base` installs it only later.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `baremetal-deployment`: keyrings and `br_netfilter` are in place before the first apt cache
  update and sysctl reload.

## Impact

- Branch: `fix/replay-blockers`. Release: patch (`fix:`).
- Files: `ansible/playbook.yml`, new `ansible/roles/host_prerequisites/`,
  `ansible/roles/{crio,k8s,helm}/tasks/`, README, CLAUDE.md, CHANGELOG.
- Host: a new `/etc/modules-load.d/br_netfilter.conf`. `br_netfilter` was already loaded by every
  run; it now also survives reboots.
- No new download source: the same three key URLs, fetched once more per run.

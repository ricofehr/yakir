## Why

Every sysctl yakir sets is lost at each reboot of a recent Ubuntu host. `linux_hardening`,
`base` (swappiness), `crio` (IPv4 forwarding) and `k8s` (the `net.bridge.*` settings) write
them to `/etc/sysctl.conf`. That file is owned by no package any more, and nothing in
`/etc/sysctl.d/` links to it, so `systemd-sysctl` never reads it at boot. The values come back
only when the next replay sets them live: the first replay after a reboot always reports
changes.

`net.ipv4.conf.all.rp_filter` also flip-flops. The hardening writes 2, while Cilium's own
`/etc/sysctl.d/99-zzz-override_cilium.conf` sets 0 whenever `systemd-sysctl` runs (at boot,
or when interfaces appear). Every replay therefore reports a change, and the live value
depends on which of the two ran last.

## What Changes

- Every sysctl yakir sets is written to its own file under `/etc/sysctl.d/`, which
  `systemd-sysctl` applies at every boot:
  - `60-yakir-hardening.conf`: the hardening list;
  - `60-yakir-bridge.conf`: the `net.bridge.*` settings.

  The prefix sorts the files after Ubuntu's defaults (`50-`, `55-`), next to the existing
  `60-yakir-inotify.conf`, and before Cilium's `99-zzz` override.
- `net.ipv4.conf.all.rp_filter` is 0 when the CNI is Cilium and 2 otherwise.
  - 0 is Cilium's own requirement and the value its override file sets.
  - `net.ipv4.conf.default.rp_filter` stays 2. The kernel uses the larger of `all` and the
    interface's own value, so the host's own interfaces keep loose filtering.
- The swappiness task of `base` and the IPv4 forwarding task of `crio` are removed. The
  hardening list already sets both values, earlier in the same play.
- yakir's own lines are removed from `/etc/sysctl.conf`, but only lines with exactly the
  key and value yakir wrote, with a backup of the file. A line with another value is kept. This
  matters where the file is still applied (an older Ubuntu with its `99-sysctl.conf` link):
  there, a leftover line sorting after the new files would override them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `host-hardening`:
  - reverse-path filtering follows the CNI (`all` is 0 with Cilium);
  - the hardening sysctls survive a reboot.
- `baremetal-deployment`: the deployment's other sysctls survive a reboot, and yakir leaves
  none of its own lines in `/etc/sysctl.conf`.

## Impact

- Branch: `fix/persistent-sysctls`. Release: patch (`fix:`).
- Files:
  - `ansible/roles/linux_hardening/{tasks/kernel.yml,vars/main.yml}`;
  - `ansible/roles/base/tasks/attributes.yml`, `ansible/roles/crio/tasks/main.yml`;
  - `ansible/roles/k8s/tasks/prerequisites.yml`;
  - README (hardening bullet, reset list), `CHANGELOG/unreleased.md`.
- Live hosts: the first replay writes the two new files and removes yakir's lines from
  `/etc/sysctl.conf` (changes, once). On a Cilium cluster the live `all.rp_filter` stays 0.
  Later replays report no sysctl change.

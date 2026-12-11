# Proposal

## Why

The preflight check makes the local-path directory a dedicated mounted filesystem, and the
role makes its root `0700` so the host's other accounts cannot reach the `0777` volume
directories below it. Nothing ties the node to that mount, though: when the filesystem is
missing at boot (a failed disk or array, an fstab line with `nofail`), the kubelet starts
anyway and the provisioner creates volumes on the root filesystem, in the bare mount point
directory, which is usually `0755`. Other accounts of the shared host can then read and
write them, and the root filesystem fills up. Raised by the security review of
`grafana-init-chown`.

## What Changes

- **`baremetal_host` role**: a `50-yakir-local-path.conf` drop-in with
  `RequiresMountsFor=<local-path dir>` and `BindsTo=<its mount unit>` for `kubelet.service`
  and `crio.service` (`baremetal_host_local_path_units`), then a systemd reload. Nothing
  restarts. The preflight refuses a local-path mount systemd has no unit file for (a mount
  made by hand), where the dependency would silently not exist after a reboot. The two
  systemd reload handlers become one.
- **README**: the caveat (how to bring the node back, `nofail`, maintenance on the mount),
  the drop-ins in the reset list, and the mount point created `0700` in the runbook.
- **CHANGELOG** entry.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement saying that the node does not run without the
  volumes' filesystem.

## Impact

- Branch: `fix/baremetal-pv-mount-dependency`.
- Files: `ansible/roles/baremetal_host/{defaults,handlers}/main.yml`,
  `ansible/roles/baremetal_host/tasks/{main,mounts,preflight,slices}.yml`, `README.md`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- The VM paths do not run `baremetal_host`; they are unchanged.

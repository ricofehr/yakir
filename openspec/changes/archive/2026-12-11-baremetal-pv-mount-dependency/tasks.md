# Tasks

## 1. Role

- [x] 1.1 `ansible/roles/baremetal_host/tasks/mounts.yml`: drop-in directory and `50-yakir-local-path.conf` (`RequiresMountsFor`, `BindsTo`) for each of `baremetal_host_local_path_units`, notifying a systemd reload
- [x] 1.2 Import it from `tasks/main.yml`; default `baremetal_host_local_path_units: [kubelet.service, crio.service]`; one systemd reload handler for slices and units
- [x] 1.3 Preflight: name the mount unit and refuse a mount without a unit file

## 2. Docs

- [x] 2.1 README caveat and reset list
- [x] 2.2 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 On the bare-metal host: the units list the mount in `RequiresMountsFor`, depend on its mount unit, and kept running (same main PID); a replay changes nothing; the preflight passes on an fstab mount
- [x] 3.3 Grep the diff and the change folder for personal or lab data

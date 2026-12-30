## Context

See proposal.md for the problem. As found on an Ubuntu 26.04 host:

**Boot-time sysctl sources**
- `/usr/lib/sysctl.d/`: `50-default.conf` sets `default` and `*.rp_filter` to 2;
  `55-network-security.conf` sets `default` and `all` to 2.
- `/etc/sysctl.d/`: yakir's `60-yakir-inotify.conf`, then Cilium's `99-zzz-override_cilium.conf`.
  The Cilium file sets `lxc*` and `cilium_*` to 0, then `all` to 0.
- `/etc/sysctl.conf` is not read: no `99-sysctl.conf` link, owned by no package.

**Live after a boot**
- `all` 0, `default` 2.
- The host's own interfaces read 2.
- `cilium_host` and every `lxc*` interface read 0.

**Writers in yakir today**
- `ansible.posix.sysctl` with its default file, `/etc/sysctl.conf`:
  - `linux_hardening` (33 keys, including `vm.swappiness` and `net.ipv4.ip_forward`);
  - `base` (`vm.swappiness` again);
  - `crio` (`net.ipv4.ip_forward` again, `reload: true`);
  - `k8s` (`net.bridge.bridge-nf-call-ip{,6}tables`).
- Only the inotify limit uses its own `sysctl_file`.
- `cni_plugin` reaches every play as an extra variable (`deploy-to-baremetal` always passes
  `-e cni_plugin=…`).

## Goals / Non-Goals

**Goals:**
- yakir's sysctls hold after a reboot, with no replay needed.
- No sysctl task reports a change on a replay, Cilium or not.

**Non-Goals:**
- Changing any other hardening value.
- Touching Cilium's own file, or Ubuntu's defaults.
- Reboot-testing the bare-metal host. The node carries the cluster: `systemctl restart
  systemd-sysctl` reapplies every file the same way a boot does, and is the live check.

## Decisions

### One `sysctl.d` file per role, prefix `60-yakir-`
- `linux_hardening` writes `60-yakir-hardening.conf`; `k8s` writes `60-yakir-bridge.conf`.
- `60-` sorts after Ubuntu's `50-`/`55-` defaults, which the values must override (`55-` sets
  `all.rp_filter=2`). It sorts before Cilium's `99-zzz`, which must keep the last word on its
  own interfaces. It also matches the existing `60-yakir-inotify.conf`.
- Alternatives considered:
  - One shared file: two roles editing one file couple them.
  - A `99-sysctl.conf` link to `/etc/sysctl.conf`: that changes the host's own boot behaviour
    for every line the owner keeps there, which a shared host must not get.

### `all.rp_filter` follows the CNI
The value is `0 if cni_plugin == 'cilium' else 2`, worked out in the role's vars.
- With Cilium, 0 is what Cilium documents and writes. Writing 2 is what made every replay
  report a change, and after a reboot Cilium's file wins anyway.
- The host's own interfaces keep 2 from Ubuntu's `50-default.conf` (`net.ipv4.conf.*.rp_filter = 2`,
  applied to existing interfaces at boot and by udev to new ones) and `default`. Since the kernel takes the larger of `all` and the interface's
  value, loose filtering on them is unchanged.
- Alternative considered: dropping the `all` key from the hardening list. Then the role no
  longer states the value it relies on, and on a non-Cilium host the result would depend on
  Ubuntu's defaults alone.

### Drop the duplicate tasks
- `base`'s swappiness and `crio`'s IPv4 forwarding set the same values as the hardening list,
  in the same play, which runs first. Kept, each would need its own file and would write the
  same key twice.
- Their `core` tag is shared with `linux_hardening`, so a tag-scoped replay still sets both.

### Remove only yakir's exact lines from `/etc/sysctl.conf`
- One `ansible.builtin.replace` pass per role, guarded by a `stat` of the file (regular file,
  symlinks followed), with one alternation of whole lines: `^[ \t]*(?:<key>[ \t]*=[ \t]*<value>|…)[ \t]*$`.
  A change leaves one backup of the file per role. A first version looped `lineinfile` per key,
  which wrote one backup per removed line.
- The list covers the keys and values earlier versions wrote: the hardening list,
  `all.rp_filter=2` (the old value), and the two bridge keys.
- `ansible.posix.sysctl` with `state: absent` would drop the key whatever its value, so it
  would also remove a line the owner wrote. That is not acceptable on a shared host.
- Where `/etc/sysctl.conf` is still applied (a `99-sysctl.conf` link, sorting after `60-`),
  a leftover yakir line would override the new file. The removal keeps the two consistent.

### Reload per file
`ansible.posix.sysctl` with `sysctl_file` and its default `reload: true` runs `sysctl -p`
on that file only. The live value is set at once, and the bridge keys still need
`br_netfilter`, which `host_prerequisites` loads (now and at boot) before any sysctl task.
At boot, `systemd-modules-load` runs before `systemd-sysctl`.

## Risks / Trade-offs

- [The first replay reports changes on every host (new files, removed lines)] → Expected,
  once. The live values do not move, except a non-Cilium host whose live `all.rp_filter`
  already reads 2.
- [A host's owner relies on yakir's lines in `/etc/sysctl.conf`] → The same values now live
  in `/etc/sysctl.d/`, where they apply at boot, which they did not before.
- [An owner's file sorting after `60-` sets another value] → The owner's file wins at boot,
  as it should on a shared host. The next replay sets yakir's value live again and reports
  the change.

## Migration Plan

1. Merge, then run `deploy-yakir --ansible-tags core,controlplane` on the bare-metal host.
   The two files are written and yakir's lines leave `/etc/sysctl.conf`.
2. Run `sudo systemctl restart systemd-sysctl`, then compare the hardening values, `all`/NIC
   `rp_filter` and the bridge keys to before. Replay the same tags and expect no sysctl change.
3. Rollback: revert the PR. The old version writes back to `/etc/sysctl.conf`. Delete the two
   `60-yakir-*.conf` files.

## Context

`base/tasks/apt_keyring.yml` writes a pinned key into a keyring (scratch gpg home, minimal export,
fingerprint assert, copy by content). `crio`, `k8s` and `helm` include it with their own URL,
path and fingerprint from their defaults, just before installing their packages. The first apt
cache update of a run is in `base` (`Install locales package`), and `crio` updates again before
`k8s` ever runs. apt refuses to update while any configured repository has an expired signature.

`br_netfilter` is loaded by `crio` and `k8s` with `community.general.modprobe` and no
persistence; the `k8s` role writes `net.bridge.bridge-nf-call-ip{,6}tables=1` into
`/etc/sysctl.conf`. `ansible.posix.sysctl` reloads that whole file after each change (`base`,
`linux_hardening`, `crio`), and the reload fails on the `net.bridge` keys while the module is out.

## Goals / Non-Goals

**Goals:** a replay heals an expired-but-extended upstream key on its own, and runs after a
reboot; no duplicated key settings.

**Non-Goals:** handling an upstream key rotation (new fingerprint): the run still stops at the
fingerprint check, on purpose.

## Decisions

1. **A dedicated role, `host_prerequisites`, placed after `baremetal_host` and `internal_repos`
   and before `base`.** `baremetal_host` keeps failing first, before anything changes. `base`
   including `k8s` would invert role dependencies; `pre_tasks` would run before `baremetal_host`.
2. **`include_role … tasks_from: apt_keyring`** for `crio`, `k8s` and `helm`. It loads each role's
   defaults, so the URL, path and fingerprint stay where they are. Each role's main tasks include
   the same file, so a role run alone (or with its own tag) still writes its keyring.
3. **Every keyring is written, even on a fresh host** where the repository line does not exist
   yet: a keyring no source line names is inert, and it saves a stat-and-guard. Helm only on the
   managers (`when: inventory_hostname in groups['managers']`), where its repository lives.
4. **Tags:** `core`, like the rest of the first play, plus `controlplane` and `worker`, so a replay scoped to the second or third play (whose `helm`/`crio` steps update the apt cache) still refreshes the keyrings first.
5. **`persistent: present`** on the `br_netfilter` modprobe (community.general 12.2.0 writes
   `/etc/modules-load.d/br_netfilter.conf`), in the new role first and on the `k8s` load (reachable alone through its tags),
   rather than switching every sysctl task to `reload: false`: the `net.bridge` settings in
   `/etc/sysctl.conf` then also apply at boot, as the cluster expects.

## Risks / Trade-offs

- One more download of each key per run → negligible; no change reported when the key is the same.
- A key URL down makes the run fail earlier than before → it would have failed at the package
  step anyway.

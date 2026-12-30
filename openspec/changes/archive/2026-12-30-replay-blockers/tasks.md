## 1. Keyring steps per role

- [x] 1.1 `crio`: move the `Add the cri-o repository signing key` include into `tasks/apt_keyring.yml`; `tasks/main.yml` includes it
- [x] 1.2 `k8s`: same for `Add the Kubernetes repository signing key` (from `tasks/packages.yml`)
- [x] 1.3 `helm`: same for `Add the Helm repository signing key`

## 2. Early refresh

- [x] 2.1 New role `ansible/roles/host_prerequisites` (`tasks/main.yml`): load `br_netfilter` with `persistent: present`, then `include_role` `crio`, `k8s` and `helm` (`helm` on managers only) with `tasks_from: apt_keyring`
- [x] 2.2 `playbook.yml`: `host_prerequisites` after `internal_repos`, before `base`, tags `core`, `controlplane`, `worker` (tag-scoped replays refresh the keyrings first too)
- [x] 2.3 README role list and CLAUDE.md playbook order: `host_prerequisites`
- [x] 2.5 `host_prerequisites` installs `gnupg` (no cache update) before the keyring steps, which run gpg before `base` installs it
- [x] 2.4 `persistent: present` on the `br_netfilter` load of `k8s` (reachable alone through its tags); README reset list names `/etc/modules-load.d/br_netfilter.conf`

## 3. Checks

- [x] 3.1 `ansible-lint` (production) and `--syntax-check` pass
- [x] 3.2 `CHANGELOG/unreleased.md`: a Bug Fix bullet
- [x] 3.3 `openspec validate replay-blockers --strict`

## 4. Live check (after merge, with the owner's go)

- [x] 4.1 A replay on the bare-metal host: the keyring tasks report no change, the Kubernetes keyring still expires 2029, and `/etc/modules-load.d/br_netfilter.conf` exists (written once, no change on a second replay)
  - Full replay right after a reboot (`br_netfilter` unloaded): `failed=0`; `br_netfilter` loaded and persisted before the first sysctl task, keyring tasks `ok`, the Kubernetes key valid until 2029. A second run of the first play reported `br_netfilter` `ok`; its one change was `rp_filter`, which Cilium's sysctl override resets (pre-existing, unrelated)

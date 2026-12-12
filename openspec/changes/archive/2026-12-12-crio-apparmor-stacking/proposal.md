# Proposal

## Why

On an Ubuntu 26.04 host (AppArmor 5, `kernel.apparmor_restrict_unprivileged_unconfined=1`),
the runtime cri-o ships applies a container's AppArmor profile as a stack on its own
`unconfined` label instead of switching to it, so every container runs as
`crio-default//&unconfined`. cri-o's built-in `crio-default` lets a container signal and trace
peers labelled exactly `crio-default`, so the kernel denies signals between a container's own
processes. Seen on the bare-metal node: PostgreSQL 18 (CloudNativePG) hangs forever at initdb
(its I/O workers wake backends with SIGURG), which takes Keycloak, Open WebUI and LiteLLM
down with it; every Go program loses its preemption signal; `ps` cannot read its own
container's processes.

## What Changes

- **`crio` role, every deployment path**: installs and loads `yakir-container`, cri-o's
  default container profile (containers/common's template, rule for rule and with no `abi` line,
  as cri-o compiles it) plus the same signal and ptrace rules for the profile stacked on
  `unconfined`, in both orders; a cri-o drop-in
  (`/etc/crio/crio.conf.d/20-yakir-apparmor.conf`) makes it the default profile; cri-o restarts
  when the drop-in changes, right away (running containers keep theirs). Tagged `apparmor`, like the
  BuildKit profile, so a live cluster takes it with `--ansible-tags apparmor`. Skipped where the
  kernel does not enforce AppArmor.
- **CHANGELOG** entry; README: the profile in the AppArmor section and the role table, and
  rootless BuildKit's limit in the bare-metal caveats.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement saying that a container's processes can signal
  one another on a host whose kernel stacks the container profile.

## Impact

- Branch: `fix/crio-apparmor-stacking`.
- Files: `ansible/roles/crio/{defaults,tasks,handlers}/main.yml`,
  `ansible/roles/crio/templates/{apparmor-container,crio-apparmor.conf}.j2`, `README.md`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- Containers started before the change keep `crio-default` until recreated.
- Out of scope: rootless BuildKit on such a host. Its user namespace is created under the
  stacked `unconfined` label, which Ubuntu moves to its `unprivileged_userns` profile; no
  container-side profile can lift that. It needs a host decision
  (`kernel.apparmor_restrict_unprivileged_userns`) or a different BuildKit mode.

# Tasks

## 1. Role

- [x] 1.1 `templates/apparmor-container.j2`: containers/common's default template (no `abi` line), plus signal and ptrace rules for the profile stacked on `unconfined`, both orders
- [x] 1.2 `tasks/main.yml`: check AppArmor, install and load the profile, cri-o drop-in `20-yakir-apparmor.conf`, all tagged `apparmor`
- [x] 1.3 `handlers/main.yml`: restart cri-o, flushed right after the drop-in; default `crio_apparmor_profile`

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry, README bare-metal caveat

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 On an Ubuntu 26.04 node: a fresh pod with `allowPrivilegeEscalation: false` signals its child (`unconfined//&yakir-container`) and root in a container can still create a user namespace; the stuck CloudNativePG initdb pods, recreated, finish and the clusters become healthy; a replay changes nothing
- [x] 3.3 Grep the diff and the change folder for personal or lab data

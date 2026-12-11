# Tasks

## 1. Role

- [x] 1.1 `cni_cilium_operator_replicas: 2` in `ansible/roles/cni/defaults/main.yml`, passed as `operator.replicas` in `ansible/roles/cni/tasks/cilium.yml`
- [x] 1.2 `ansible/group_vars/leader/cni`: 1 on bare metal, 2 elsewhere

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 Render the value for both paths
- [ ] 3.3 On the bare-metal host: the deploy passes the Cilium wait with one operator replica
- [x] 3.4 Grep the diff and the change folder for personal or lab data

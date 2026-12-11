# Tasks

## 1. Role

- [x] 1.1 `initChownData.enabled: false` in Grafana's values in `ansible/roles/monitoring/tasks/main.yml`

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 On the bare-metal host: a `monitoring` run brings Grafana back Ready on its existing volume, and a pod deletion afterwards comes back Ready
- [x] 3.3 Grep the diff and the change folder for personal or lab data

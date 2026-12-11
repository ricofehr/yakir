# Proposal

## Why

The Grafana chart's `init-chown-data` container runs `chown -R 472:472 /var/lib/grafana` as
root, but with every capability dropped except `CHOWN`. Grafana creates `csv`, `pdf` and `png`
there as `472:472` with mode `0700`, which root without `DAC_OVERRIDE` or `DAC_READ_SEARCH`
cannot enter on a local-path (hostPath) volume, where the kubelet applies no `fsGroup`. The
first start works on an empty volume; every later restart (an upgrade, a node reboot, a values
change) fails in `Init:Error`, and Grafana stays down. Seen on the bare-metal path after a
replay restarted the pod.

## What Changes

- **`monitoring` role**: Grafana's values set `initChownData.enabled: false`. The chart already
  runs Grafana with `fsGroup: 472`, which the kubelet applies to Rook block volumes, and a new
  local-path volume is created `0777`.
- **CHANGELOG** entry.

## Capabilities

### New Capabilities

### Modified Capabilities

- `cluster-monitoring`: adds a requirement saying that Grafana restarts on a volume it already
  wrote.

## Impact

- Branch: `fix/grafana-init-chown`.
- Files: `ansible/roles/monitoring/tasks/main.yml`, `CHANGELOG/CHANGELOG-1.5.md`.
- The next `monitoring` run upgrades the Grafana release once (the pod template loses its init
  container), which restarts Grafana.

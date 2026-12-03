# Proposal

## Why

Alertmanager currently routes firing workload alerts only to the NextSRE gateway (`http://gateway.nextsre.svc.cluster.local:9302/api/v1/alerts`). If NextSRE or its LLM backend is unavailable, operators receive no notification when alerts fire or resolve, and cluster rebuilds do not automatically provision the `nextsre-ntfy-auth` Secret required by the in-cluster `ntfy` server and agents.

## What Changes

- In `ansible/roles/monitoring`:
  - Provision Secret `alertmanager-ntfy-token` (`token`) in `monitoring_namespace` when absent, reusing `alertmanager-token` from `nextsre/nextsre-ntfy-auth` if it already exists or generating a valid `tk_<29 lowercase alnum>` token otherwise (never overwriting an existing token on replay).
  - Mount `alertmanager-ntfy-token` into Alertmanager at `/etc/alertmanager/secrets/ntfy` and add a `ntfy` webhook receiver targeting `http://ntfy.<nextsre-ns>.svc.cluster.local/alerts?template=alertmanager` with `send_resolved: true` and Bearer auth.
  - Add a parallel route for `severity =~ "warning|critical|fatal"` to the `ntfy` receiver following the `nextsre` route (`continue: true`) so both NextSRE investigation and direct raw firing/resolved notifications run independently.
- In `ansible/roles/gitops`:
  - Provision Secret `nextsre-ntfy-auth` (`auth-users`, `auth-tokens`, `nextsre-token`, `alertmanager-token`) in `nextsre` when absent (reusing `alertmanager-ntfy-token` from the monitoring namespace when already provisioned so both sides match on fresh rebuilds), using bcrypt password hashes and `tk_<29 lowercase alnum>` tokens with `no_log: true`.

## Capabilities

### New Capabilities
<!-- None — extends existing cluster-monitoring and nextsre-platform-prereqs capabilities. -->

### Modified Capabilities
- `cluster-monitoring`: Add authenticated Alertmanager webhook receiver `ntfy` (`?template=alertmanager`, `send_resolved: true`) routed in parallel with `nextsre` for `warning|critical|fatal` alerts, backed by `alertmanager-ntfy-token`.
- `nextsre-platform-prereqs`: Idempotently provision `nextsre-ntfy-auth` in the `nextsre` namespace during GitOps bootstrap, synchronizing its `alertmanager-token` with the monitoring namespace's `alertmanager-ntfy-token` without overwriting existing credentials on replay.

## Impact

- **Branch:** `feat/alertmanager-ntfy-route`
- **Files:**
  - `ansible/roles/monitoring/defaults/main.yml`
  - `ansible/roles/monitoring/tasks/main.yml`
  - `ansible/roles/gitops/defaults/main.yml`
  - `ansible/roles/gitops/tasks/main.yml`
  - `ansible/group_vars/leader/gitops`
- **Lint / verification:** `ansible-lint` matching `.github/workflows/ansible-lint.yml`, plus live `--ansible-tags monitoring,gitops` check.
- **Out of scope:** Deploying the `ntfy` pod or Ingress (already managed in the GitOps app repository).

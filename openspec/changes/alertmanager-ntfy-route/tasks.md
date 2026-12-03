# Tasks

## 1. Alertmanager ntfy Receiver and Token Provisioning

- [x] 1.1 Add `monitoring_ntfy_token_secret`, `monitoring_ntfy_auth_secret`, and `monitoring_ntfy_webhook_url` defaults to `ansible/roles/monitoring/defaults/main.yml`; verify with `ansible-lint`.
- [x] 1.2 Update `ansible/roles/monitoring/tasks/main.yml` to idempotently provision `alertmanager-ntfy-token` (reusing `nextsre/nextsre-ntfy-auth`'s `alertmanager-token` if present, else generating a `tk_`-prefixed token, `no_log: true`), mount it at `/etc/alertmanager/secrets/ntfy`, configure the `ntfy` webhook receiver (`send_resolved: true`), and add the parallel `ntfy` route after `nextsre`; verify with `ansible-lint`.

## 2. Idempotent GitOps Provisioning of `nextsre-ntfy-auth`

- [x] 2.1 Add `gitops_ntfy_auth_secret`, `gitops_monitoring_namespace`, and `gitops_alertmanager_ntfy_token_secret` defaults to `ansible/roles/gitops/defaults/main.yml` (wiring `gitops_monitoring_namespace: "{{ monitoring_namespace }}"` in `ansible/group_vars/leader/gitops`) and idempotent `nextsre/nextsre-ntfy-auth` provisioning (reusing `alertmanager-ntfy-token` when present, bcrypt hashing on controller via `stdin`, `no_log: true`) to `ansible/roles/gitops/tasks/main.yml`; verify with `ansible-lint`.

## 3. Lint and OpenSpec Validation

- [x] 3.1 Run `ansible-lint` (matching `.github/workflows/ansible-lint.yml`) and `openspec validate alertmanager-ntfy-route --strict` and verify zero errors or warnings.

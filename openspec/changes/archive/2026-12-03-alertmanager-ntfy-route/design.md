# Design

## Context

See `proposal.md` for motivation and scope. `ansible/playbook.yml` runs `monitoring` before `gitops`. Alertmanager already mounts `alertmanager-nextsre-token` at `/etc/alertmanager/secrets/nextsre` and routes `severity =~ "warning|critical|fatal"` alerts to `nextsre` with `continue: true`. The in-cluster `ntfy` server in namespace `nextsre` exposes `http://ntfy.nextsre.svc.cluster.local/alerts`, supports the built-in `?template=alertmanager` Go template natively, and reads users and tokens from `nextsre/nextsre-ntfy-auth` (`auth-users`, `auth-tokens`, `nextsre-token`, `alertmanager-token`).

## Goals / Non-Goals

**Goals:**
- Route raw firing and resolved `warning|critical|fatal` alerts directly from Alertmanager to `ntfy` on a dedicated `alerts` topic (`?template=alertmanager`, `send_resolved: true`), independent of NextSRE/LLM availability.
- Keep `alertmanager-ntfy-token` (in the monitoring namespace) and `nextsre-ntfy-auth` (in `nextsre`) strictly least-privilege (Alertmanager only sees its own write-only `alerts` token) and synchronized across both fresh rebuilds and replays.

**Non-Goals:**
- Shipping a custom Alertmanager Go template ConfigMap into `ntfy` (the built-in `?template=alertmanager` renders firing/resolved titles, status, severity, and summary cleanly out of the box).
- Reflecting `nextsre-ntfy-auth` into the monitoring namespace (that would expose `auth-users` and `nextsre-token` to Alertmanager).

## Decisions

### 1. Direct Alertmanager webhook to `ntfy` with `?template=alertmanager`
- **Choice:** Configure receiver `ntfy` with `url: "http://ntfy.{{ monitoring_nextsre_namespace }}.svc.cluster.local/alerts?template=alertmanager"`, `send_resolved: true`, and `http_config.authorization` Bearer token read from `/etc/alertmanager/secrets/ntfy/token`.
- **Rationale:** Zero extra bridge pods to operate, native firing/resolved formatting, and a separate `alerts` topic avoids duplicating NextSRE's `triage` cards on `nextsre`.

### 2. Two-way idempotent secret synchronization without Reflector leakage
- **Choice:**
  - `monitoring` checks `monitoring_namespace/alertmanager-ntfy-token`. When absent, it checks `nextsre/nextsre-ntfy-auth` for `alertmanager-token` (supporting live clusters where `nextsre-ntfy-auth` already exists); if absent there too, it generates `tk_<29 lowercase alnum>` and writes `monitoring_namespace/alertmanager-ntfy-token` (`token`).
  - `gitops` checks `nextsre/nextsre-ntfy-auth` for all four required keys (`auth-users`, `auth-tokens`, `nextsre-token`, `alertmanager-token`). When absent, it reads `monitoring_namespace/alertmanager-ntfy-token` (reusing its `token`, or generating a new `tk_...` token if absent), generates random passwords + `tk_...` tokens for `admin` and `nextsre`, hashes passwords with Python `bcrypt` on the Ansible controller (`delegate_to: localhost`, `stdin:`, `no_log: true`), and creates `nextsre/nextsre-ntfy-auth`.
- **Rationale:** Works regardless of role order or pre-existing live Secrets, never overwrites existing credentials on replay, and never mirrors admin/NextSRE credentials into the monitoring namespace.

### 3. Controller-side Python `bcrypt` hashing
- **Choice:** Hash generated passwords with `python3 -c 'import bcrypt, sys; print(bcrypt.hashpw(sys.stdin.read().encode(), bcrypt.gensalt(10)).decode())'` on `localhost` (`delegate_to: localhost`, `stdin:`, `no_log: true`, `changed_when: false`).
- **Rationale:** Produces standard `$2b$10$...` hashes accepted natively by Go's `x/crypto/bcrypt` in `ntfy` without requiring `passlib` or `apache2-utils`/`htpasswd` on the controller or manager nodes.

## Risks / Trade-offs

- **Ansible controller needs Python `bcrypt` when creating `nextsre-ntfy-auth` from scratch:** → Standard Debian/Ubuntu `python3-bcrypt` package; on existing clusters where `nextsre-ntfy-auth` already exists, the block is skipped completely.
- **No manual password printout:** On a fresh rebuild, the generated `admin` password is stored only in `nextsre/nextsre-ntfy-auth` (`auth-users` hash) and `auth-tokens` (`admin` bearer token), matching the headless bootstrap posture of `keycloak` and `neo4j`; operators can extract the `admin` bearer token from `kubectl -n nextsre get secret nextsre-ntfy-auth` for client sign-in.

# v1.15.0

## Changes by Kind

### Improvement

- Route Alertmanager's warning, critical and fatal alerts to an ntfy topic as well, so operators are paged even when NextSRE is down
- Provision the ntfy credentials (nextsre-ntfy-auth, alertmanager-ntfy-token) once and keep them in step on replays, never overwriting a populated Secret

# v1.6.0

## Changes by Kind

### Improvement

- Add a reloader role deploying stakater reloader, which rolls a workload when a configmap or a secret it references changes, instead of needing a manual kubectl rollout restart
- Keep reloader opt-in per workload (reloader.stakater.com/auto), so installing it restarts nothing in the existing platform stack

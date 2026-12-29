# Unreleased

## Changes by Kind

### Improvement


### Bug Fix

- Limit every pod to 4096 processes and threads (`k8s_pod_pids_limit`), so a fork bomb in a CI job pod cannot exhaust the node's process table

# v1.14.1

## Changes by Kind

### Bug Fix

- Size the Prometheus server volume at 20Gi (monitoring_prometheus_storage_size): the chart's 8Gi default filled up with WAL segments and crash-looped Prometheus

# v1.14.0

## Changes by Kind

### Improvement

- Admit the watched application namespaces (gitops_watched_app_namespaces) as destinations of the root AppProject, without whitelisting them as cluster resources

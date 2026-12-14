## ADDED Requirements

### Requirement: The node has room for its pods' inotify watchers
Every node, VM clusters included, SHALL allow `k8s_inotify_max_user_instances` (default 8192)
inotify instances per user, persisted across reboots, so that
containers running as root do not exhaust the kernel default of 128 together.

#### Scenario: Node built with the kernel default
- **WHEN** the deployment runs on a node whose `fs.inotify.max_user_instances` is 128
- **THEN** it reads 8192 afterwards, and `/etc/sysctl.d/60-yakir-inotify.conf` holds that value

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** the task reports no change

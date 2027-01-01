# Proposal

## Why

A yakir cluster has no record of what happens on its hosts or through its API: there is no
auditd, kube-apiserver runs without an audit policy, and nothing watches what containers do at
runtime. A shell opened in a pod, a `kubectl exec`, a write below `/etc` or a change to
`sudoers` leaves no trace an operator can look up afterwards and raises no alert. These clusters
now run CI jobs for public repositories and tenant VMs, so that gap matters more than before.
kube-bench also fails its kube-apiserver audit-log checks for the same reason.

## What Changes

- **Falco on every node** (new role, always on): the modern eBPF driver, with the chart, its
  images, the rules and the plugins pinned to versions and digests and never updated at runtime.
  The rules cover:
  - an interactive shell in a container;
  - outbound connections: logged at Notice, and alerted (Warning) when they come from a
    namespace on a configurable no-egress list, or go to the nodes' own addresses or to
    link-local / metadata addresses;
  - writes below `/etc` and the binary directories inside containers;
  - `kubectl exec` / `attach`, through the k8saudit plugin, which receives the API server's audit
    events over a loopback webhook on each manager.
  Falcosidekick forwards events of Warning and above to the existing Alertmanager, which already
  routes them to ntfy and NextSRE. Falco's JSON output reaches Loki through the existing Fluent
  Bit pipeline.
- **auditd on every host** (new role, always on): yakir's own rules file covering the identity
  files, sudoers, the sshd configuration, the Kubernetes configuration and PKI, the kubelet's
  configuration, cron, systemd units, and privileged commands run by human users. auditd rotates
  its own log files. The host's other audit rules are left as they are, and the rules are never
  locked with immutable mode.
- **kube-apiserver audit logging through kubeadm**:
  - an audit policy: Metadata by default and for Secrets, ConfigMaps and token requests (never
    their bodies); RequestResponse for RBAC changes; nothing for noisy read-only system traffic
    and health endpoints;
  - the audit log file flags (`--audit-log-path`, `maxage` 30, `maxbackup` 10, `maxsize` 100),
    so kube-bench's audit-log checks pass;
  - a batch-mode webhook to Falco.
  These settings go into the kubeadm template for new clusters, and are applied to a running
  control plane one manager at a time.
- **Log shipping**: Fluent Bit also tails the API server audit log (`job=kube-audit`) and the
  auditd log (`job=auditd`), and runs on control-plane nodes too.
- **kube-bench**: its audit-log checks (1.2.17-1.2.20, CIS 1.12) pass. The misspelt
  `bench_cis_version` that kept it on CIS 1.8 was fixed on main by #127.

## Capabilities

### New Capabilities

- `runtime-security`: Falco on every node — driver, pinned artifacts, the rule set, the k8saudit
  source, and alert and log routing.
- `host-audit`: auditd on every host — the rules yakir adds, how it coexists with the host's own
  rules, log rotation, and shipping to Loki.
- `api-audit`: kube-apiserver audit logging — the policy, the log file and its retention, the
  webhook to Falco, applying it to new and running control planes, shipping to Loki, and the
  kube-bench audit checks.

### Modified Capabilities

None. The Alertmanager routing (`cluster-monitoring`) is reused as it is.

## Impact

- **Branch**: `feat/falco-auditd-audit-log`.
- **Roles**:
  - new `falco` (leader play) and `host_audit` (host play);
  - `k8s`: the kubeadm template, and a live-control-plane task file for the audit settings;
  - `logcollect`: Fluent Bit inputs and tolerations;
  - `bench`: the variable name fix;
  - `playbook.yml`, `group_vars`.
- **Running clusters**:
  - each kube-apiserver restarts once, one manager at a time;
  - auditd is installed on every host;
  - Fluent Bit rolls out again;
  - a new `kube-falco` namespace at Pod Security `privileged`.
- **Load**: Falco on every node, and a larger Loki ingestion volume. API audit at Metadata is the
  biggest new stream: the policy drops system reads and health checks to keep it down.
- **Docs**: a new README section with the live-cluster replay and how to revert it.
- **Release**: a `feat` (minor), with release notes in `CHANGELOG/unreleased.md`.

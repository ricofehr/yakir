# Unreleased

## Changes by Kind

### Improvement

- Falco on every node (modern eBPF, pinned chart, images and plugins): shells, outbound connections and writes in containers, kubectl exec and attach through its k8saudit source; Warning and above reach Alertmanager, every event Loki.
- auditd on every host, with yakir's rules (identity, sudoers, sshd, Kubernetes, kubelet, cron and systemd files, root commands run by people) and log rotation.
- kube-apiserver audit log through kubeadm, on new and running clusters (one manager at a time): Metadata by default, RBAC changes in full, noisy system reads left out, rotated to pass kube-bench's audit-log checks.
- Fluent Bit runs on the control plane too and ships the API audit log (`job=kube-audit`) and the auditd log (`job=auditd`) to Loki.

### Bug Fix



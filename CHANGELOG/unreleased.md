# Unreleased

## Changes by Kind

### Improvement



### Bug Fix

- etcd runs as a non-root `etcd` user and owns its data directory (CIS 1.1.12)
- The API server verifies kubelet serving certificates, now approved by kubelet-csr-approver at install and at every renewal (CIS 1.2.5)
- Profiling is off on the API server, controller manager and scheduler (CIS 1.2.15, 1.3.2, 1.4.1)
- The kubelet unit, kubeadm's drop-in and the kubelet configuration are mode 0600 (CIS 4.1.1, 4.1.9)
- `/etc/kubernetes/kubeadm.conf`, which holds the bootstrap token, is root-only (0600), and only the inventory's nodes may request a kubelet serving certificate
- The bench role runs the configured CIS 1.12 benchmark instead of 1.8, and shows the failed checks



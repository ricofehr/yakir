# Proposal

## Why

The kube-bench run of a fresh bare-metal install still reports seven automated FAILs that are
not about audit logging: etcd's data directory is owned by root (1.1.12), the API server does
not verify kubelet serving certificates (1.2.5), the API server, controller manager and
scheduler serve profiling endpoints (1.2.16 / 1.3.2 / 1.4.1 in CIS 1.8), and the kubelet's unit
file and configuration are world-readable (4.1.1, 4.1.9). Verifying kubelet certificates also
exposes a latent fault: kubelet serving CSRs are approved once, blindly, at install, and nothing
approves their renewals, so `kubectl logs`/`exec` would stop working within a year. The
cluster is about to be reinstalled from scratch, which is the moment to get these right.

## What Changes

- **etcd runs as a dedicated non-root `etcd` user** on every manager: a system user and group
  `etcd`, `/var/lib/etcd` owned `etcd:etcd` mode 0700, and the etcd static pod running with that
  UID/GID through a kubeadm patch. etcd serves with its own copies of its certificates, owned by
  it outside kubeadm's PKI directory, which stays `root:root` (CIS 1.1.19). A path unit copies
  them again when kubeadm renews the originals. kubeadm's certificate phase runs before init (and
  before a manager's join) so the copies exist before etcd first starts.
- **Profiling is off** on the API server, controller manager and scheduler (`--profiling=false`).
- **The API server verifies kubelet serving certificates** against the cluster CA
  (`--kubelet-certificate-authority`).
- **Kubelet serving CSRs are approved by a controller**: the pinned `kubelet-csr-approver`
  chart, installed right after the CNI, approves a CSR only when its node name is one of the
  inventory's nodes and each IP address is one of the inventory's node addresses. It runs on the
  managers only and its image is pinned by digest. The postinstall
  task that approved every pending CSR is removed. The role checks that the API server reaches
  each kubelet over verified TLS.
- **Kubelet files are 0600**: the kubelet unit and kubeadm's drop-in through a `dpkg-statoverride`
  (kept across package upgrades), and `/var/lib/kubelet/config.yaml`.
- **The bench role runs the intended benchmark and surfaces failures**: the misspelt
  `becnh_cis_version` in `group_vars/leader/bench` is corrected (the run moves from CIS 1.8 to
  1.12, where profiling is 1.2.15), and the run prints its `[FAIL]` lines and totals.
- Control-plane flags and the etcd user apply to **fresh installs only**; a running cluster
  keeps its static pod manifests. File modes, the approver and the bench output apply on every
  replay.

## Capabilities

### New Capabilities
- `control-plane-hardening`: CIS-benchmark settings of the control plane and the kubelet that
  yakir installs: non-root etcd, profiling off, verified kubelet serving certificates and their
  approval, kubelet file permissions, and the kube-bench report.

### Modified Capabilities

## Impact

- Branch: `fix/kube-bench-findings` (stacked on `feat/falco-auditd-audit-log`, which owns the
  audit-log checks; both add `apiServer.extraArgs` to `kubeadm.conf.j2`).
- `ansible/roles/k8s`: `templates/kubeadm.conf.j2`, `templates/kubeadm-join.conf.j2`,
  `tasks/kubeadm.yml`, `tasks/main.yml`, new `tasks/etcd_user.yml`, `tasks/kubelet_files.yml`,
  `templates/etcd+strategic.yaml.j2`, `defaults/main.yml`.
- New role `ansible/roles/csr_approver` (+ `group_vars`), wired into `ansible/playbook.yml`
  after `cni`; `ansible/roles/postinstall/tasks/main.yml` loses the blanket approval.
- `ansible/roles/bench/tasks/main.yml`, `ansible/group_vars/leader/bench`.
- New dependency: Helm chart `kubelet-csr-approver` (postfinance), image from ghcr.io.
- `README.md`: components table, a section on the control-plane hardening, the CIS TODO line.

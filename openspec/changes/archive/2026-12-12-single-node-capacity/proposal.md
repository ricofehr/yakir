# Proposal

## Why

On the bare-metal node every pod of the cluster runs on one kubelet. With the GitOps
applications it reached 104 of the kubelet's default 110 pods, and a rolling restart then left
pods Pending ("Too many pods"); CI job pods and review deployments add more. Separately, the
Loki gateway's chart requires one gateway per node, and its rollout surges: on a single node
the new pod never schedules beside the old one, so every restart of the gateway hangs.

## What Changes

- **`k8s` role**: `k8s_max_pods` (default 110; 250 on bare metal, which Cilium's /24 per node
  holds) set in the kubeadm KubeletConfiguration, and on a running node written into
  `/var/lib/kubelet/config.yaml` (kubelet restarted) and kubeadm's `kubelet-config` ConfigMap,
  so `kubeadm upgrade` keeps it.
- **`logcollect` role**: the Loki gateway rolls out with `maxSurge: 0`, on every path.
- **README** (bare-metal caveats, also the BuildKit note now that ai-factory runs it in a pod
  user namespace) and **CHANGELOG**.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement saying that the single node has room for the
  cluster's pods and that its rollouts do not need a second node.

## Impact

- Branch: `fix/single-node-capacity`.
- Files: `ansible/roles/k8s/{defaults/main.yml,tasks/main.yml,tasks/max_pods.yml,templates/kubeadm.conf.j2}`,
  `ansible/group_vars/all/k8s`, `ansible/roles/logcollect/tasks/main.yml`, `README.md`,
  `CHANGELOG/CHANGELOG-1.5.md`.
- VM clusters keep 110 (the value is written explicitly, the same as the default).

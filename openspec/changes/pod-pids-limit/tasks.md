## 1. Kubelet limits

- [x] 1.1 Add `k8s_pod_pids_limit` (4096) and `k8s_kubelet_limits` to the k8s role's defaults, and
  `podPidsLimit` to `kubeadm.conf.j2`.
- [x] 1.2 Rename `max_pods.yml` to `kubelet_limits.yml`, writing every entry of `k8s_kubelet_limits`
  to the node's kubelet file and to kubeadm's ConfigMap; tag its import `kubelet-limits`.
- [x] 1.3 README and `CHANGELOG/unreleased.md`.
- [x] 1.4 `ansible-lint`, the role's Jinja rewrite checked on a configuration with the limit
  absent, with `maxPods` only, and with both set.

## 2. Live

- [ ] 2.1 After merge, on the bare-metal host: note the kubelet's `ActiveEnterTimestamp`, run
  `deploy-yakir --ansible-tags kubelet-limits`, then a replay. Verify: `podPidsLimit: 4096` in the
  node's file and in `kubelet-config`, the kubelet restarted once (new timestamp, unchanged on the
  replay), the replay reports `changed=0`.
- [ ] 2.2 Recreate the pods that predate the limit: `buildkitd` in `ai-build` first, then the other
  workloads (rollout restart, as after the pod MTU change). Verify: `pids.max` reads 4096 in
  `buildkitd`'s pod cgroup and in no pod cgroup reads `max`; every Argo CD application stays
  Synced/Healthy.
- [ ] 2.3 Fork bomb check: a throwaway pod (deadline 60 s) running a fork bomb. Verify: its
  `pids.current` stops at 4096, `pids.events` counts `max` events, the node stays Ready; the pod
  is deleted afterwards.

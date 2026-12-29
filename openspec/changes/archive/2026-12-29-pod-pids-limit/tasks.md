## 1. Kubelet limits

- [x] 1.1 Add `k8s_pod_pids_limit` (4096) and `k8s_kubelet_limits` to the k8s role's defaults, and
  `podPidsLimit` to `kubeadm.conf.j2`.
- [x] 1.2 Rename `max_pods.yml` to `kubelet_limits.yml`, writing every entry of `k8s_kubelet_limits`
  to the node's kubelet file and to kubeadm's ConfigMap; tag its import `kubelet-limits`.
- [x] 1.3 README and `CHANGELOG/unreleased.md`.
- [x] 1.4 `ansible-lint`, the role's Jinja rewrite checked on a configuration with the limit
  absent, with `maxPods` only, and with both set.

## 2. Live

- [x] 2.1 After merge, on the bare-metal host: note the kubelet's `ActiveEnterTimestamp`, run
  `deploy-yakir --ansible-tags kubelet-limits`, then a replay. Verify: `podPidsLimit: 4096` in the
  node's file and in `kubelet-config`, the kubelet restarted once (new timestamp, unchanged on the
  replay), the replay reports `changed=0`.
- [x] 2.2 Recreate the pods that predate the limit: `buildkitd` in `ai-build` first, then the other
  workloads (rollout restart, as after the pod MTU change). Verify: `pids.max` reads 4096 in
  `buildkitd`'s pod cgroup and in no pod cgroup reads `max`; every Argo CD application stays
  Synced/Healthy. Done, except the four static control-plane pods, which still read `max` until
  they are recreated (next reboot, or a manifest moved out and back).
- [x] 2.3 Fork bomb check: a throwaway pod (deadline 60 s) running a fork bomb. Verify: its
  `pids.current` stops at 4096, `pids.events` counts `max` events, the node stays Ready; the pod
  is deleted afterwards.

Live evidence (single bare-metal node):

- 2.1: first run `ok=7 changed=3` (node file, restart handler, ConfigMap). Read back afterwards:
  `/var/lib/kubelet/config.yaml` and the `kubelet-config` ConfigMap both hold `podPidsLimit: 4096`, and
  the kubelet's live configuration (`/configz`) reports 4096. The kubelet restarted once; the replay
  reported `ok=6 changed=0` and left its start time unchanged.
- 2.2: `buildkitd` recreated first, its pod cgroup reads `pids.max` 4096. Then every Deployment,
  StatefulSet and DaemonSet restarted, the three CNPG clusters restarted through `restartedAt`, the
  ARC listener pods and the operator-managed pods (KubeVirt, ToolHive MCP servers, `graph-cypher`)
  deleted. 112 pod cgroups read 4096; the four static control-plane pods still read `max` until they
  are recreated (next reboot, or a manifest moved out and back): their UID is the manifest hash, so a
  restart keeps their cgroup. They run no untrusted code. 16/16 Argo CD applications Synced/Healthy,
  3/3 CNPG clusters healthy.
- 2.3: a non-root pod (uid 65534, all capabilities dropped, 1 CPU / 2Gi) ran `f(){ f|f & }; f`:
  `pids.current` held at 4096 for 30 s, `pids.events` counted 2491 `max` events, the node stayed
  Ready with a load average near 2; the namespace was deleted.

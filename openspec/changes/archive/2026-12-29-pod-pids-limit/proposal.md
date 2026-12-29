## Why

Nothing limits how many processes a pod may hold. The node runs the CI jobs of public
repositories, whose fork pull requests run once a maintainer approves them: a fork bomb in one
job pod can fill the host's process table and stop every workload on the single node. The
README has said so since the runners arrived, and asked for a limit before public
repositories use them.

## What Changes

- The kubelet's `podPidsLimit` is set to `k8s_pod_pids_limit` (default 4096) on a fresh install
  (kubeadm configuration) and on a running node (`/var/lib/kubelet/config.yaml` and kubeadm's
  `kubelet-config` ConfigMap), next to `maxPods`; `max_pods.yml` becomes `kubelet_limits.yml`,
  which writes both from `k8s_kubelet_limits`, under the new tag `kubelet-limits`.
- README: the "Not set here: a PID limit" caveat becomes the limit's description.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `baremetal-deployment`: a requirement bounds the processes of each pod.

## Impact

Branch: `fix/pod-pids-limit`. Files: `ansible/roles/k8s/{defaults/main.yml,tasks/main.yml,
tasks/kubelet_limits.yml,templates/kubeadm.conf.j2}`, `README.md`, `CHANGELOG/unreleased.md`.
Applying it on a running node restarts the kubelet once (running containers keep running). The
kubelet sets a pod's limit when it creates the pod, so pods already running keep none until they
are recreated: the rollout restarts them, `buildkitd` first. A
pod that needs more than 4096 processes and threads fails to fork past it: the busiest pod
measured uses about 130, the whole node about 3000.

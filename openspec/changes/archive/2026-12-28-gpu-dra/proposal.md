# Proposal

## Why

The lab's local LLM is moving from a workstation into the cluster, onto the bare-metal node's
AMD GPUs. The node needs a way to hand those GPUs to a pod without hostPath, privileged pods or
PCI addresses in git. Kubernetes DRA with AMD's `k8s-gpu-dra-driver` does that: devices are
published as ResourceSlices and injected through CDI. A spike on the live node showed that the
driver publishes every card and that a non-root pod gets them through one claim. This change
makes that install part of the stack, so ai-factory's inference engine (next MR) can claim the
GPUs. It also pre-creates the namespace of the Kubernetes-native claw agent.

## What Changes

- New `--gpu` switch on `deploy-to-baremetal` (only there: the VM paths have no GPU), setting
  `global_gpu_enabled`.
- New `gpu` role, run on the leader after `virtualization`, tag `gpu`, only when the switch
  is on:
  - prechecks before anything changes: the cluster serves `resource.k8s.io/v1`, and cri-o
    on every node has CDI enabled with the spec directory the driver writes to;
  - installs AMD's `k8s-gpu-dra-driver` chart (v1.1.0). The chart archive is pinned by
    sha256 and both its images by digest. It goes into a `kube-amd-gpu` namespace at Pod
    Security `privileged`, with the `gpu.amd.com` DeviceClass;
  - postchecks: the kubelet-plugin pods are Ready and the driver publishes at least one
    device.
- Monitoring: node_exporter's `drm` collector is enabled when the switch is on (VRAM and
  busy metrics of amdgpu cards). Without the switch, monitoring stays exactly as it is.
- GitOps: the gitops role always creates the namespace `ai-claw`, at Pod Security
  `restricted`. It is a destination of the ai-factory AppProject but not a whitelisted
  Namespace, so the Namespace object stays the role's.
- README: the switch, the role, how to apply it to a live node, and the revert procedure.
  The revert must also remove what a driver uninstall leaves behind: the ResourceSlice, the
  CDI spec file and the kubelet plugin directory.

## Capabilities

### New Capabilities

- `gpu-devices`: how the cluster makes a node's GPUs allocatable through DRA. Covers the
  switch, the prechecks, the pinned driver, the DeviceClass and the published devices.

### Modified Capabilities

- `factory-bootstrap`: the role creates and owns the `ai-claw` namespace at Pod Security
  `restricted`, and the AppProject admits it as a destination only.
- `cluster-monitoring`: node_exporter collects DRM (GPU) metrics when the GPU switch is on.

## Impact

- Branch: `feat/gpu-dra`
- Code: `deploy-to-baremetal`, `ansible/playbook.yml`, new `ansible/roles/gpu/`,
  `ansible/group_vars/all/global`, a leader group_vars file for `gpu` and `monitoring`,
  `ansible/roles/monitoring/tasks/main.yml`, `ansible/roles/gitops/{defaults,tasks}/main.yml`,
  `README.md`.
- New external dependency: the `rocm.github.io/k8s-gpu-dra-driver` Helm repository and the
  `docker.io/rocm/k8s-gpu-dra-driver` + `docker.io/busybox` images. They run privileged on
  every node of a GPU cluster, which is why they are pinned.
- Live node: the deploy wrapper gains `--gpu`. Apply with
  `--ansible-tags gpu,monitoring,gitops`. The workloads that use the GPUs come with
  ai-factory's next MR.
- Follow-up (separate yakir MR, before ai-factory's claw chart): an admission policy that
  pins the claw agent pods' image in `ai-claw`.

# v1.24.0

## Changes by Kind

### Improvement

- Add opt-in GPU devices through Dynamic Resource Allocation, enabled by deploy-to-baremetal --gpu: refused with --sizing small (no monitoring there); a gpu role that checks the DRA API, that amdgpu is loaded and cri-o's CDI directory before anything is installed, then deploys AMD's k8s-gpu-dra-driver (chart pinned by sha256, images by digest) in kube-amd-gpu at Pod Security privileged with the gpu.amd.com DeviceClass and no extended-resource mapping, and fails unless the driver publishes a device; the same switch turns on node_exporter's drm collector
- Create the ai-claw namespace at Pod Security restricted on every cluster with GitOps, admitted as a destination of the ai-factory AppProject only

# gpu-devices Specification

## Purpose
Makes a node's GPUs allocatable to pods through Kubernetes Dynamic Resource Allocation, so a
workload claims them by DeviceClass instead of host paths, privileged mode or PCI addresses.

## Requirements

### Requirement: Prechecks run before anything is installed
With the switch on, the GPU role SHALL first check that the cluster serves the
`resource.k8s.io/v1` API, that every node has the amdgpu kernel driver loaded, and that cri-o
on every node lists the driver's CDI spec directory among its CDI directories. If a check fails, it SHALL stop the run and
name the failure, and nothing SHALL have been applied.

#### Scenario: CDI directory missing from cri-o
- **WHEN** a node's cri-o configuration does not list the driver's CDI spec directory
- **THEN** the run fails naming that node and directory, and no GPU resource was created

#### Scenario: amdgpu not loaded
- **WHEN** a node has no amdgpu kernel driver loaded
- **THEN** the run fails naming that node, and no GPU resource was created

#### Scenario: DRA API not served
- **WHEN** the API server does not serve `resource.k8s.io/v1`
- **THEN** the run fails before the driver is installed

### Requirement: The DRA driver is the pinned release
The GPU role SHALL install AMD's `k8s-gpu-dra-driver` chart only from the archive whose sha256
it pins, with the driver and init images pinned by digest, in the namespace `kube-amd-gpu`
enforcing Pod Security `privileged`. An archive with another checksum SHALL be refused before
anything is applied.

#### Scenario: The archive changed upstream
- **WHEN** the downloaded chart archive does not match the pinned checksum
- **THEN** the run fails and no release is installed or upgraded

#### Scenario: Rendered images
- **WHEN** the installed release's DaemonSet is inspected
- **THEN** every container image reference carries a `@sha256:` digest

### Requirement: GPUs are offered through the gpu.amd.com DeviceClass
With the switch on, the cluster SHALL have a DeviceClass `gpu.amd.com` that selects the
devices of driver `gpu.amd.com`, and SHALL NOT map a classic extended resource onto it. The
GPU role SHALL fail unless the kubelet-plugin pods are Ready and the driver publishes at least
one device in a ResourceSlice.

#### Scenario: A healthy GPU node
- **WHEN** the GPU role finishes on a node with AMD GPUs bound to `amdgpu`
- **THEN** `kubectl get resourceslices` lists at least one device of driver `gpu.amd.com`, and the DeviceClass exists

#### Scenario: No device published
- **WHEN** the driver runs but publishes no device
- **THEN** the run fails, naming the missing devices

#### Scenario: A pod claims every GPU
- **WHEN** a non-root pod with all capabilities dropped uses a ResourceClaim with `allocationMode: All` on `gpu.amd.com`
- **THEN** it starts with the GPUs' device nodes injected through CDI, without hostPath or privileged mode

### Requirement: The role is idempotent
A replay of the GPU role on a node where it already ran SHALL report no change.

#### Scenario: Second run
- **WHEN** `deploy-to-baremetal --gpu --ansible-tags gpu` runs twice
- **THEN** the second run reports `changed=0` for the role's tasks

### Requirement: GPU support is a switch, off by default
`deploy-to-baremetal` SHALL accept `--gpu`, which turns GPU support on. Without it the GPU role
SHALL NOT run. Turning the switch off on a live cluster SHALL NOT uninstall anything; removal
is the documented revert procedure.

#### Scenario: Deploying without the switch
- **WHEN** a new cluster is deployed without `--gpu`
- **THEN** there is no `kube-amd-gpu` namespace, no DRA driver release and no `gpu.amd.com` DeviceClass

### Requirement: A GPU pod stuck on unresolvable CDI devices is replaced
With the switch on, every GPU node SHALL delete, within three minutes, any pod bound to it that
a controller owns, that uses a resource claim, that is older than two minutes, and whose
container waits with `CreateContainerError` on unresolvable CDI devices. It SHALL act only with
that node's own kubelet credentials and log each deletion.

#### Scenario: Claim left stale by a reboot
- **WHEN** after a reboot a Deployment's pod holding a GPU claim waits on "unresolvable CDI devices"
- **THEN** the pod is deleted within three minutes, and its replacement starts with a new claim

#### Scenario: Bare pod
- **WHEN** a pod with no controller hits the same error
- **THEN** it is left alone

#### Scenario: Pod without a claim or another error
- **WHEN** a pod has no resource claim, or waits with another reason or message
- **THEN** it is left alone

#### Scenario: Pod just created
- **WHEN** a matching pod is younger than two minutes
- **THEN** it is left alone until it is older

### Requirement: Only GPU nodes run the recovery
The recovery SHALL be installed and enabled on the GPU nodes only, and removed from a node that
is no longer one. A replay SHALL report no change.

#### Scenario: Node without GPU
- **WHEN** the GPU role runs on a cluster where a node has no GPU
- **THEN** that node has no recovery timer

#### Scenario: Replay
- **WHEN** the GPU role runs again on a node where the recovery is installed
- **THEN** its tasks report no change

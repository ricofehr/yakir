# virtual-machine-runtime Specification

## Purpose
Lets a cluster built by this repository import disk images into persistent volumes and run
virtual machines on its worker nodes, for platforms that offer machines rather than
containers.

## Requirements

### Requirement: The virtual machine runtime is opt-in
CDI and KubeVirt SHALL be deployed only when the cloud-in-k8s prerequisites switch is on. With
the switch off, which is the default, neither SHALL be installed.

#### Scenario: Default deployment
- **WHEN** the playbook runs without the switch
- **THEN** no CDI or KubeVirt resource is created

#### Scenario: On a live cluster
- **WHEN** an operator runs the playbook with the switch and only the `virtualization` tag
- **THEN** only the CDI and KubeVirt tasks run

### Requirement: Release manifests are pinned by checksum
The operator and custom-resource manifests of CDI v1.67.0 and KubeVirt v1.10.0 SHALL be
applied only when each matches its pinned SHA-256 checksum.

#### Scenario: A release asset was replaced
- **WHEN** any of the four downloaded manifests does not match its pinned checksum
- **THEN** the run fails before anything is applied to the cluster

### Requirement: CDI is available
With the switch on, the cluster SHALL run CDI v1.67.0, and the run SHALL wait until its `CDI`
resource reports Available.

#### Scenario: After the virtualization step
- **WHEN** the step completes
- **THEN** `cdi` reports the condition Available

#### Scenario: Replay
- **WHEN** the step runs again on a cluster where CDI is available
- **THEN** the run reports no change to CDI

### Requirement: KubeVirt is available with declarative volume hotplug
With the switch on, the cluster SHALL run KubeVirt v1.10.0 with the feature gate
`DeclarativeHotplugVolumes` enabled, and the run SHALL wait until its `KubeVirt` resource
reports Available. The feature gate SHALL be part of the resource as first applied, so that
no replay ever leaves the cluster without it.

#### Scenario: After the virtualization step
- **WHEN** the step completes
- **THEN** `kubevirt` reports the condition Available and its configuration lists `DeclarativeHotplugVolumes`

#### Scenario: Replay
- **WHEN** the step runs again on a cluster where KubeVirt is available
- **THEN** the `KubeVirt` resource is not modified

### Requirement: Guests run on hardware virtualisation only
KubeVirt SHALL NOT be configured to emulate the guests' processor. The run SHALL fail when no
node offers hardware virtualisation to KubeVirt once it is available.

#### Scenario: Workers expose KVM
- **WHEN** the step completes on a cluster whose workers have `/dev/kvm`
- **THEN** at least one node reports an allocatable `devices.kubevirt.io/kvm` above zero and the configuration does not set `useEmulation`

#### Scenario: No node exposes KVM
- **WHEN** KubeVirt is available and no node reports an allocatable `devices.kubevirt.io/kvm` above zero
- **THEN** the run fails with a message saying that nested or hardware virtualisation is missing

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
resource reports Available. The run SHALL NOT apply back the versions of the
`cdis.cdi.kubevirt.io` CRD that the CDI operator retires (`v1alpha1`), and SHALL refuse a
manifest whose `cdis` CRD is missing, duplicated, or left without a stored version.

#### Scenario: After the virtualization step
- **WHEN** the step completes
- **THEN** `cdi` reports the condition Available

#### Scenario: Replay
- **WHEN** the step runs again on a cluster where CDI is available
- **THEN** the run reports no change to CDI

#### Scenario: Version retired by the operator
- **GIVEN** a cluster whose `cdis.cdi.kubevirt.io` CRD lists only `v1beta1`, after the operator
  retired `v1alpha1`
- **WHEN** the step runs
- **THEN** the task deploying the CDI operator reports no change, and the CRD's generation does
  not change

#### Scenario: Unexpected CRD in a new release
- **GIVEN** an operator manifest whose `cdis` CRD would have no stored version once the retired
  versions are removed
- **WHEN** the step runs
- **THEN** the run fails before applying the CDI operator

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

### Requirement: CDI can provision volumes on the block StorageClass

With the switch on, once CDI is available, the `virtualization` role SHALL set the CDI
StorageProfile of `virtualization_storage_class` to `virtualization_storage_profile`. It SHALL
wait for CDI to create the profile first, and SHALL fail when the profile never appears or its
status does not list the claim property sets.

#### Scenario: Default settings

- **WHEN** `virtualization_storage_class` and `virtualization_storage_profile` are not
  overridden
- **THEN** the profile of `local-path` has the claim property set `ReadWriteOnce`/`Filesystem`
  only, clone strategy `copy`, import-cron source format `pvc`

#### Scenario: Provisioner unknown to CDI

- **GIVEN** a StorageClass whose provisioner CDI does not recognise, and a
  `virtualization_storage_profile` naming its claim property sets
- **WHEN** the virtualization step completes
- **THEN** the StorageProfile's spec holds those claim property sets and strategies, and its
  status lists them

#### Scenario: Replay

- **WHEN** the step runs again with the same values
- **THEN** the task setting the StorageProfile reports no change

#### Scenario: Profile changed by hand

- **GIVEN** a StorageProfile patched by hand to other claim property sets
- **WHEN** the step runs
- **THEN** the profile holds the role's values again

#### Scenario: CDI rejects the settings

- **GIVEN** a `virtualization_storage_profile` with a claim property set CDI rejects, such as
  one without a volume mode
- **WHEN** the step runs
- **THEN** the run fails, saying the StorageProfile status does not list the sets

#### Scenario: StorageClass missing

- **GIVEN** a `virtualization_storage_class` that names no StorageClass
- **WHEN** the step runs
- **THEN** the run fails after waiting, naming the StorageClass to check

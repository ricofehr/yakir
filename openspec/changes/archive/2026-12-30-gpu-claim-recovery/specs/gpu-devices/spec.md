## ADDED Requirements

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

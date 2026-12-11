## ADDED Requirements

### Requirement: The node does not run without the volumes' filesystem
On bare metal, the kubelet and the container runtime SHALL require the filesystem mounted
on the local-path directory and stop when it goes away, so that a boot or an unmount without
it leaves the node stopped instead of creating volumes on the root filesystem. The run SHALL
refuse a local-path mount that systemd has no unit for (neither `/etc/fstab` nor a `.mount`
file), since the dependency would not hold after a reboot.

#### Scenario: Boot without the volumes' filesystem
- **WHEN** the host boots and the filesystem behind the local-path directory is not mounted
- **THEN** neither the kubelet nor cri-o starts, and the host's other services are not affected

#### Scenario: Running node
- **WHEN** the role adds the dependency on a host whose node is running
- **THEN** systemd is reloaded and neither the kubelet nor cri-o restarts

#### Scenario: Mount without a unit
- **WHEN** the local-path directory is mounted by hand, with no fstab line or `.mount` unit
- **THEN** the run fails before changing anything and says to declare the mount in `/etc/fstab`

#### Scenario: Unmount while the node runs
- **WHEN** the mount unit of the local-path directory is stopped while the node runs
- **THEN** the kubelet and cri-o stop with it

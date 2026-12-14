# pod-network-mtu Specification

## Purpose
Keep the pod network's MTU in line with the node's uplink, so that Cilium never falls back to the loopback MTU and pods advertise a TCP MSS the path can carry.

## Requirements

### Requirement: Cilium's MTU follows the node's uplink
The `cni` role SHALL hand Cilium an explicit MTU, by default the MTU of the leader's
default-route interface, overridable with `cni_cilium_mtu`, so that pod interfaces never
take the loopback MTU when Cilium detects no native device.

#### Scenario: Bare-metal node behind a bridge
- **WHEN** Cilium is deployed on a node whose default route leaves through a bridge with MTU 1500
- **THEN** `cilium-config` holds `mtu: "1500"`, and a new pod's interface has an MTU of 1500 and its routes `mtu 1450` in VXLAN tunnel mode

#### Scenario: Operator override
- **WHEN** the run sets `cni_cilium_mtu` to 9000
- **THEN** `cilium-config` holds `mtu: "9000"`

### Requirement: The agents apply a changed MTU
When the MTU handed to Cilium differs from the one its agents run with, the role SHALL
restart the agents once, node by node, and SHALL NOT restart them when it is unchanged.

#### Scenario: Cluster built with the detected MTU
- **WHEN** the role runs on a cluster whose agents carry no MTU record
- **THEN** the agents restart once and their pod template records the MTU

#### Scenario: Replay
- **WHEN** it runs again with the same MTU
- **THEN** the agents are not restarted

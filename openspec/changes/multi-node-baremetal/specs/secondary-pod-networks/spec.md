## ADDED Requirements

### Requirement: The external network for NAT gateways is optional, operator-defined and on every node
When the operator supplies an external CIDR, gateway and excluded ranges, the cluster SHALL have
a macvlan NetworkAttachmentDefinition `ovn-vpc-external-network` in `kube-system`, without IPAM
and naming no interface (each node attaches it through its default-route interface), and a
Kube-OVN Subnet of the same name with those values. With none supplied, neither SHALL exist;
with only some, the run SHALL fail. Only documentation ranges SHALL appear in the repository.

#### Scenario: External network supplied
- **WHEN** the `multus` step runs with a CIDR, a gateway and excluded ranges
- **THEN** the attachment and the Subnet exist, the attachment names no `master`, the Subnet's provider is `ovn-vpc-external-network.kube-system`, and its excluded ranges are the ones supplied

#### Scenario: External network not supplied
- **WHEN** the `multus` step runs without an external CIDR
- **THEN** no attachment and no Subnet are created, and the run succeeds

#### Scenario: Half an external network
- **WHEN** some of the values are supplied and others are empty, for instance a CIDR without excluded ranges
- **THEN** the run fails with a message naming the empty values, before Multus or either resource is deployed

#### Scenario: Node whose uplink is not its default route
- **WHEN** a node's `interface` is `eth1` while its default route leaves through `br0`
- **THEN** the run fails naming the node and both interfaces, before Multus is deployed

## REMOVED Requirements

### Requirement: The external network for NAT gateways is optional and operator-defined
**Reason**: The attachment no longer names one interface for the whole cluster; replaced by "The external network for NAT gateways is optional, operator-defined and on every node".
**Migration**: None: on a single node the default-route interface is the one the flag named, which the preflight checks.

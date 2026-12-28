## ADDED Requirements

### Requirement: The node registers its host address
Every node, VM clusters included, SHALL register with the cluster under the address the deployment reaches it on
(`--host-ip` on bare metal), whatever other addresses its interfaces carry and in whatever order they appear at
boot, so that the ingress address, a VIP or a NAT address never becomes the node's InternalIP. The setting SHALL
persist across reboots and SHALL be in place before the node first joins the cluster.

#### Scenario: Fresh bare-metal install
- **WHEN** `deploy-to-baremetal --host-ip 192.0.2.10 --ingress-ip 192.0.2.250` builds the cluster
- **THEN** the node's InternalIP is `192.0.2.10` from its first registration

#### Scenario: Reboot with the ingress address configured first
- **WHEN** the host reboots and the ingress address is on the interface before the host address
- **THEN** the node's InternalIP is still the host address

#### Scenario: VM node with a second address on its interface
- **WHEN** a VM cluster node reached at `192.0.2.20` also carries a NAT address or the keepalived VIP
- **THEN** its InternalIP is `192.0.2.20`

#### Scenario: Running node registered with another address
- **WHEN** the deployment runs on a live node whose InternalIP is not its host address
- **THEN** the kubelet restarts once and the node's InternalIP becomes the host address

#### Scenario: Replay
- **WHEN** it runs again on a node already registered with its host address
- **THEN** the task reports no change and the kubelet is not restarted

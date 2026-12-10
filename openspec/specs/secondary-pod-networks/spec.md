# secondary-pod-networks Specification

## Purpose
Lets a cluster built by this repository attach pods to networks other than the primary CNI's,
so that a platform can give its workloads virtual private networks and NAT gateways while
every other pod keeps the cluster's own network.

## Requirements

### Requirement: Secondary pod networks are opt-in
The secondary network stack SHALL be deployed only when the cloud-in-k8s prerequisites switch
is on. With the switch off, which is the default, a deployment SHALL leave the primary CNI's
configuration, the nodes' CNI directory and the set of installed components as they were
before this capability existed.

#### Scenario: Default deployment
- **WHEN** the playbook runs without the switch
- **THEN** no Kube-OVN, Multus or external network resource is created, and Cilium is deployed with exclusive ownership of the CNI directory as before

#### Scenario: One step at a time on a live cluster
- **WHEN** an operator runs the playbook with the switch and only one of the tags `cni`, `kubeovn` or `multus`
- **THEN** only that step's tasks run

### Requirement: The primary CNI shares the CNI directory
With the switch on and Cilium as the CNI plugin, Cilium SHALL be configured not to own the
nodes' CNI configuration directory exclusively, and its agents SHALL be restarted so that
every node runs with the new setting before the run continues. Its tunnel mode, its use of
kube-proxy and its other settings SHALL NOT change.

#### Scenario: First run with the switch on a cluster that was exclusive
- **WHEN** the `cni` step runs with the switch on a cluster whose Cilium configuration says exclusive
- **THEN** the configuration says non-exclusive, the agent daemonset is rolled out once, and the run waits until every agent is ready

#### Scenario: Replay
- **WHEN** the `cni` step runs again with the switch on
- **THEN** the agents are not restarted

#### Scenario: A run cut short before the restart
- **WHEN** a run stops after the configuration was changed but before the agents were restarted, and the `cni` step runs again
- **THEN** the agents are restarted by that second run

#### Scenario: Running pods keep their network
- **WHEN** the agents restart
- **THEN** pods that were already running are not restarted and keep their addresses

### Requirement: Cilium does not take the CNI directory back from Multus
A run that would configure Cilium as exclusive owner of the CNI directory SHALL fail, before
changing anything, when the Multus daemon is present on the cluster.

#### Scenario: The switch was forgotten on an opted-in cluster
- **WHEN** the `cni` step runs without the switch on a cluster where Multus is deployed
- **THEN** the run fails with a message naming the missing switch, and neither Cilium's configuration nor its agents are touched

#### Scenario: Going back on purpose
- **WHEN** Multus has been removed and the `cni` step runs without the switch
- **THEN** Cilium is exclusive again and its agents are restarted once

### Requirement: Kube-OVN runs next to the primary CNI
With the switch on, the cluster SHALL run Kube-OVN v1.17.2 in non-primary mode, with its
central components on the nodes labelled `kube-ovn/role=master`, a label every manager SHALL
carry. Its CNI configuration SHALL sort after the primary CNI's on every node, so that a pod
with no network attachment gets its network from the primary CNI alone.

#### Scenario: A plain pod after Kube-OVN is installed
- **WHEN** a pod without any network attachment annotation is created
- **THEN** it gets one interface, with an address from the cluster's pod CIDR, served by the primary CNI

#### Scenario: Central components on the managers
- **WHEN** the `kubeovn` step completes
- **THEN** every manager carries the `kube-ovn/role=master` label and all Kube-OVN pods are ready

#### Scenario: Replay on an unhealthy Kube-OVN
- **WHEN** the `kubeovn` step runs again with nothing to change while a Kube-OVN pod is not ready
- **THEN** the run waits for it and fails if it does not become ready

#### Scenario: The chart archive changed
- **WHEN** the downloaded Kube-OVN chart archive does not match its pinned checksum
- **THEN** the run fails before anything is installed

### Requirement: Multus fronts pod networking
With the switch on, the cluster SHALL run the Multus v4.3.2 thick daemonset on every node,
using the image of that release and a memory limit of 512Mi, from a manifest whose checksum
is pinned. Multus SHALL delegate a pod's default network to the primary CNI.

#### Scenario: A plain pod after Multus is installed
- **WHEN** a pod without any network attachment annotation is created
- **THEN** it becomes ready with an address from the cluster's pod CIDR, and its network status names the primary CNI as its default network

#### Scenario: The upstream manifest changed
- **WHEN** the downloaded manifest does not match the pinned checksum
- **THEN** the run fails before anything is applied

#### Scenario: The image substitution did not apply
- **WHEN** the manifest no longer contains the image reference the role replaces
- **THEN** the run fails rather than deploying a floating image tag

### Requirement: Without Cloud NAT, a pod only gets the attachments of its own namespace
When no external network is configured, Multus SHALL run with namespace isolation, so that a
pod cannot attach to a NetworkAttachmentDefinition of another namespace. When an external
network is configured, isolation SHALL be off: a NAT gateway pod runs in Kube-OVN's namespace
and attaches to the subnetwork of a project, which isolation would refuse.

#### Scenario: No external network
- **WHEN** the `multus` step runs without an external network and a pod then names an attachment of another namespace
- **THEN** Multus refuses the attachment

#### Scenario: External network configured
- **WHEN** the `multus` step runs with an external network
- **THEN** the Multus daemon configuration has no namespace isolation, and a NAT gateway pod in `kube-system` can attach to a subnetwork of a `cloud-<project>` namespace

#### Scenario: An external network added to a running cluster
- **WHEN** the `multus` step runs with an external network on a cluster whose Multus daemons run isolated
- **THEN** the daemons are restarted and run without isolation

#### Scenario: The isolation setting did not apply
- **WHEN** no external network is configured and the manifest no longer contains the daemon configuration the role extends
- **THEN** the run fails rather than deploying Multus without isolation

### Requirement: VPC NAT gateways are enabled
With the switch on, the ConfigMap `ovn-vpc-nat-gw-config` SHALL exist in `kube-system` with
`enable-vpc-nat-gw` set to `"true"`.

#### Scenario: After the kubeovn step
- **WHEN** the `kubeovn` step completes
- **THEN** the ConfigMap exists with that value

### Requirement: The external network for NAT gateways is optional and operator-defined
When the operator supplies an external CIDR, gateway, excluded ranges and node interface, the
cluster SHALL have a macvlan NetworkAttachmentDefinition `ovn-vpc-external-network` in
`kube-system` on that interface, without IPAM, and a Kube-OVN Subnet of the same name with
those values. When none is supplied, neither SHALL be created; when only some are, the run
SHALL fail. The repository SHALL NOT carry any address for it other than documentation ranges.

#### Scenario: External network supplied
- **WHEN** the `multus` step runs with a CIDR, a gateway and excluded ranges
- **THEN** the attachment and the Subnet exist, the Subnet's provider is `ovn-vpc-external-network.kube-system`, and its excluded ranges are the ones supplied

#### Scenario: External network not supplied
- **WHEN** the `multus` step runs without an external CIDR
- **THEN** no attachment and no Subnet are created, and the run succeeds

#### Scenario: Half an external network
- **WHEN** some of the four values are supplied and others are empty, for instance a CIDR without excluded ranges
- **THEN** the run fails with a message naming the empty values, before Multus or either resource is deployed

### Requirement: Project networks are closed to pods outside the platform
With the switch on, and before Multus is deployed, the cluster SHALL refuse the creation or
update of a pod outside the platform that replaces its default network through Multus, names
any attachment other than a bare name of its own namespace, names any attachment at all in
Kube-OVN's namespace, or carries a Kube-OVN annotation that sets its firewalling, subnet or
address.

#### Scenario: A workload names a project network
- **WHEN** a pod in `prod-hello` or `ai-llm` is created with `k8s.v1.cni.cncf.io/networks: cloud-x/subnet-a`, or with any JSON form, whatever the case of its keys or its escapes
- **THEN** the pod is refused

#### Scenario: A workload names the external network
- **WHEN** a pod outside the platform names `kube-system/ovn-vpc-external-network` (with or without spaces around the slash), or a pod of `kube-system` names `ovn-vpc-external-network`
- **THEN** the pod is refused

#### Scenario: A workload replaces its default network
- **WHEN** a pod outside the platform carries `v1.multus-cni.io/default-network`, which Multus resolves in its own namespace
- **THEN** the pod is refused

#### Scenario: A workload joins a security group
- **WHEN** a pod outside the platform carries an annotation ending in `ovn.kubernetes.io/security_groups` or `ovn.kubernetes.io/port_security`
- **THEN** the pod is refused

#### Scenario: A workload picks its subnet or address
- **WHEN** a pod outside the platform carries an annotation ending in `ovn.kubernetes.io/logical_switch`, `ip_address`, `mac_address` or `ip_pool`
- **THEN** the pod is refused

#### Scenario: Every other pod
- **WHEN** a pod without those annotations, or naming attachments of its own namespace by bare name, is created outside `kube-system`
- **THEN** it is admitted, including when it has no name yet

### Requirement: The platform's own pods are exempt from the network policy
Pods of `cloud-*` namespaces (the platform, its projects and their virtual machine launchers)
and `vpc-nat-gw-*` pods of Kube-OVN's namespace SHALL be exempt from the project network
policy, so that the platform and its NAT gateways can attach across namespaces.

#### Scenario: A platform pod
- **WHEN** a pod of a `cloud-*` namespace carries a `cloud-*` attachment and a `security_groups` annotation
- **THEN** the policy does not apply to it

#### Scenario: A NAT gateway
- **WHEN** a pod named `vpc-nat-gw-<name>-0` in `kube-system` names the external network and a `cloud-*` attachment
- **THEN** the policy does not apply to it

#### Scenario: Another pod of Kube-OVN's namespace
- **WHEN** a pod of `kube-system` whose name does not start with `vpc-nat-gw-` names any attachment
- **THEN** the pod is refused

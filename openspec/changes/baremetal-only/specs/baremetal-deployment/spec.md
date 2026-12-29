## MODIFIED Requirements

### Requirement: The deploy script targets one existing host
`deploy-to-baremetal` SHALL install the cluster on the host given by `--host-ip` without
provisioning anything, using an inventory of that host as manager, leader and only node. It is
the only deployment path: there is no sizing, and it SHALL reject `--sizing` as an unknown
option before anything runs.

#### Scenario: Plain install
- **WHEN** an operator runs `deploy-to-baremetal --host-ip 192.0.2.10 --ingress-ip 192.0.2.250 --ingress-interface br0`
- **THEN** no VM is created and the playbook runs against that one host

#### Scenario: Roles replayed on a live node
- **WHEN** the operator adds `--ansible-tags monitoring`
- **THEN** only the tagged roles run on the host

#### Scenario: A removed sizing flag
- **WHEN** the operator adds `--sizing large`
- **THEN** the script prints its usage and exits before the playbook runs

### Requirement: Defaults are documentation values
Without flags, every address default SHALL be an RFC 5737 documentation address and the
local-path directory SHALL be `/opt/k8s-pvs`.

#### Scenario: Help output
- **WHEN** an operator runs `deploy-to-baremetal -h`
- **THEN** the defaults shown are in `192.0.2.0/24` and `/opt/k8s-pvs`, and no sizing is listed

### Requirement: Local-path is the default storage
The default and only provisioned StorageClass SHALL be `local-path`, storing volumes under the
configured directory. Rook-Ceph SHALL NOT be deployed, and every role that claims a volume
(monitoring, logging, tracing, CDI) SHALL default to `local-path`.

#### Scenario: Claim without a class
- **WHEN** a PVC names no StorageClass
- **THEN** it binds to a `local-path` volume whose data sits under the configured directory

#### Scenario: No Ceph
- **WHEN** the deployment completes
- **THEN** no Rook or Ceph resource exists in the cluster

### Requirement: cloud-in-k8s prerequisites are available on bare metal
`deploy-to-baremetal` SHALL accept `--cloud-in-k8s` and the NAT external-network flags,
check them before the playbook runs, require the host and ingress addresses to be in the
NAT network, and attach the NAT gateways through the ingress interface. When ufw is active,
Kube-OVN's join network SHALL be admitted to the host.

#### Scenario: Opt-in
- **WHEN** `--cloud-in-k8s --nat-external-cidr 192.0.2.0/24 --nat-external-gateway 192.0.2.1 --nat-external-exclude-ips 192.0.2.1..192.0.2.199` is given
- **THEN** Kube-OVN, Multus, CDI and KubeVirt are installed on the single node, and the external network uses the ingress interface

#### Scenario: Host outside the NAT network
- **WHEN** `--host-ip` is not in `--nat-external-cidr`
- **THEN** the script names the address and exits before the playbook runs

#### Scenario: Not requested
- **WHEN** `--cloud-in-k8s` is not given
- **THEN** none of those components is installed

### Requirement: The node has room for its pods' inotify watchers
Every node SHALL allow `k8s_inotify_max_user_instances` (default 8192) inotify instances per
user, persisted across reboots, so that containers running as root do not exhaust the kernel
default of 128 together.

#### Scenario: Node built with the kernel default
- **WHEN** the deployment runs on a node whose `fs.inotify.max_user_instances` is 128
- **THEN** it reads 8192 afterwards, and `/etc/sysctl.d/60-yakir-inotify.conf` holds that value

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** the task reports no change

### Requirement: The only node schedules workloads
When the cluster has no worker node, the control-plane node SHALL carry no `NoSchedule`
taint, on the first run and on every re-run. Once the inventory has a worker, the deployment
SHALL no longer remove that taint; putting it back on a control plane that was made
schedulable before is left to the change that adds workers.

#### Scenario: Ordinary workload
- **WHEN** a Deployment without tolerations is created
- **THEN** its pods are scheduled on the single node

#### Scenario: Taint re-added
- **WHEN** someone re-adds the control-plane taint and the deployment runs again
- **THEN** the taint is removed

#### Scenario: Cluster with a worker
- **WHEN** the inventory's `nodes` group holds a host
- **THEN** the control plane is not made schedulable by the deployment

### Requirement: No unauthenticated API proxy on the host
The deployment SHALL NOT run a `kubectl proxy` service on any node.

#### Scenario: Loopback port
- **WHEN** the deployment completes
- **THEN** no `kubeproxy` unit runs and port 8001 is left to the host's own services

## ADDED Requirements

### Requirement: The Cilium operator replica count follows the node count
The deployment SHALL run the Cilium operator with one replica when the cluster has a single
node, since its replicas cannot share a node, and with two replicas once the cluster has more
than one node.

#### Scenario: Single node
- **WHEN** the `cni` role deploys Cilium on a cluster of one node
- **THEN** the operator Deployment has one replica, every Cilium pod becomes Ready and the
  readiness wait passes

#### Scenario: Several nodes
- **WHEN** the inventory holds a manager and a worker
- **THEN** the operator Deployment has two replicas

### Requirement: Each node registers its host address
Every node SHALL register with the cluster under the address the deployment reaches it on
(`--host-ip` for the first node), whatever other addresses its interfaces carry and in
whatever order they appear at boot, so that the ingress address or a NAT address never becomes
the node's InternalIP. The setting SHALL persist across reboots and SHALL be in place before
the node first joins the cluster.

#### Scenario: Fresh bare-metal install
- **WHEN** `deploy-to-baremetal --host-ip 192.0.2.10 --ingress-ip 192.0.2.250` builds the cluster
- **THEN** the node's InternalIP is `192.0.2.10` from its first registration

#### Scenario: Reboot with the ingress address configured first
- **WHEN** the host reboots and the ingress address is on the interface before the host address
- **THEN** the node's InternalIP is still the host address

#### Scenario: Running node registered with another address
- **WHEN** the deployment runs on a live node whose InternalIP is not its host address
- **THEN** the kubelet restarts once and the node's InternalIP becomes the host address

#### Scenario: Replay
- **WHEN** it runs again on a node already registered with its host address
- **THEN** the task reports no change and the kubelet is not restarted

### Requirement: CDI claims local-path volumes
With the cloud-in-k8s prerequisites on, CDI's StorageProfile for the default StorageClass
SHALL claim `ReadWriteOnce` Filesystem volumes and clone by copy.

#### Scenario: Bare-metal profile
- **WHEN** the `virtualization` role runs
- **THEN** the StorageProfile of `local-path` lists only `ReadWriteOnce` Filesystem and clone strategy `copy`

### Requirement: monitoring, log collection and tracing are always deployed
The deployment SHALL deploy the monitoring, log-collection and tracing stacks on every
cluster, with the tracing settings of Traefik, Argo CD, Grafana, Loki and Prometheus on.
No flag or sizing turns them off.

#### Scenario: Default deployment
- **WHEN** `deploy-to-baremetal` builds a cluster
- **THEN** `kube-monitoring`, `kube-logcollect` and `kube-tracing` hold running stacks

### Requirement: The cluster's topology comes from the inventory
The managers and workers SHALL be the hosts of the inventory's `managers` and `nodes` groups,
each addressed by its `ansible_host`, the first manager initialising the control plane and the
others joining it. No generated variables file describes the topology. Only the first
manager SHALL take the ingress address, check its ports, open it in the firewall and run
HAProxy, so that a single host answers on that address.

#### Scenario: The generated inventory
- **WHEN** `deploy-to-baremetal` runs
- **THEN** its inventory holds the host in `managers` and `leader`, the `nodes` group is empty,
  and the cluster has that one node

#### Scenario: Replay on the live node
- **WHEN** the deployment replays on a node built before this change
- **THEN** the managers, the first manager's name and address, and the certificate SANs are
  the same as before

#### Scenario: A second host in the inventory
- **WHEN** the inventory holds a host besides the first manager
- **THEN** that host does not get the ingress address, its port checks, its firewall rules or
  HAProxy

## REMOVED Requirements

### Requirement: Cilium runs one operator replica on the single node
**Reason**: Its VM scenarios go with the VM paths; replaced by "The Cilium operator replica count follows the node count".
**Migration**: None.

### Requirement: The node registers its host address
**Reason**: Its VM scenarios go with the VM paths; replaced by "Each node registers its host address".
**Migration**: None.

### Requirement: CDI provisions on local-path
**Reason**: Its VM scenarios go with the VM paths; replaced by "CDI claims local-path volumes".
**Migration**: None.

### Requirement: The VM paths keep listening on every address
**Reason**: The Vagrant and libvirt paths, and keepalived with them, are removed.
**Migration**: Use `deploy-to-baremetal`; HAProxy binds the ingress address there. Check out
`v1.24.0` to keep deploying VMs.

### Requirement: The large component set is the default
**Reason**: The sizings are removed; the former `large` set is always deployed.
**Migration**: Drop `--sizing` from wrappers; see "monitoring, log collection and tracing are
always deployed".

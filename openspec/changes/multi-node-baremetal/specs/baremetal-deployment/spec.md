## ADDED Requirements

### Requirement: The deploy script targets existing hosts
`deploy-to-baremetal` SHALL install the cluster on the hosts of the nodes file (or the one host
given by `--host-ip`) without provisioning anything: the control-plane node is manager and
leader, the others are workers. It is the only deployment path: there is no sizing, and it SHALL
reject `--sizing` as an unknown option before anything runs.

#### Scenario: Plain install
- **WHEN** an operator runs `deploy-to-baremetal --host-ip 192.0.2.10 --ingress-ip 192.0.2.250 --ingress-interface br0`
- **THEN** no VM is created and the playbook runs against that one host

#### Scenario: Roles replayed on a live node
- **WHEN** the operator adds `--ansible-tags monitoring`
- **THEN** only the tagged roles run on the hosts

#### Scenario: A removed sizing flag
- **WHEN** the operator adds `--sizing large`
- **THEN** the script prints its usage and exits before the playbook runs

### Requirement: The control plane's taint follows its role
A control-plane node with the role `controlplane+worker` SHALL carry no `NoSchedule` taint, on
the first run and on every re-run, whatever the number of workers.

#### Scenario: Ordinary workload on one node
- **WHEN** the cluster has only the control plane and a Deployment without tolerations is created
- **THEN** its pods are scheduled on the control-plane node

#### Scenario: Taint re-added
- **WHEN** someone re-adds the control-plane taint and the deployment runs again
- **THEN** the taint is removed

#### Scenario: A worker joins
- **WHEN** a worker is added to a cluster whose control plane is `controlplane+worker`
- **THEN** the control plane stays schedulable and its pods are not evicted

### Requirement: Each node uses its own uplink and volume directory
The deployment SHALL use each node's `interface` for its pod-spoofing firewall rule, and its
`local_path_dir` for its volumes: the local-path configuration SHALL list one path per node.
Only the control-plane node SHALL take the ingress address.

#### Scenario: Two nodes with different disks
- **WHEN** the control plane has `local_path_dir: /opt/k8s-pvs` and the worker `/srv/k8s-pvs`
- **THEN** a volume bound on the worker is created under `/srv/k8s-pvs`, one on the control plane under `/opt/k8s-pvs`, and each directory is a checked dedicated mount on its node

#### Scenario: Worker without the ingress interface
- **WHEN** the worker's `interface` is `eth1` and the control plane's is `br0`
- **THEN** the worker's spoofing rule names `eth1` and no ingress address is added on the worker

### Requirement: Nodes reach each other through the host firewall
On every node with an active ufw, the deployment SHALL admit, from the other nodes' host
addresses only and with the comment `yakir nodes`: 10250/tcp, 8472/udp, 4240/tcp and 9100/tcp,
and on the control plane 6443/tcp; with the cloud-in-k8s prerequisites also 6081/udp, and on the
control plane 6641-6644/tcp. Rules SHALL only be added, never reset, and the SSH rules SHALL be
left alone.

#### Scenario: Second node
- **WHEN** a worker at `192.0.2.11` joins a control plane at `192.0.2.10`, both with ufw active
- **THEN** each admits the listed ports from the other's address only, and a replay adds nothing

#### Scenario: Single node
- **WHEN** the cluster has one node
- **THEN** no `yakir nodes` rule is added

### Requirement: Pods do not reach the other nodes' tunnel and database ports
Pod traffic routed to another node SHALL be refused on the node-to-node ports that pods may not
reach on their own node, before it is masqueraded to the node's address.

#### Scenario: Pod on a worker probing the control plane
- **WHEN** a pod on the worker connects to the control plane's address on 8472/udp or 6641/tcp
- **THEN** the worker refuses it before masquerading, while the pod still reaches 6443 and 10250

## REMOVED Requirements

### Requirement: The deploy script targets one existing host
**Reason**: The script now targets the hosts of a nodes file; replaced by "The deploy script targets existing hosts".
**Migration**: None: `--host-ip` and the other single-host flags still build a one-node cluster.

### Requirement: The only node schedules workloads
**Reason**: With workers, the control plane would no longer be made schedulable, which evicts every workload of a `controlplane+worker` node; replaced by "The control plane's taint follows its role".
**Migration**: None for a single node; a cluster gaining a worker keeps its control plane schedulable.

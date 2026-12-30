## ADDED Requirements

### Requirement: The cluster's nodes are listed in a nodes file
`deploy-to-baremetal --nodes-file <path>` SHALL build the inventory from a YAML file listing the
nodes, each with `host`, `role` (`controlplane+worker` or `worker`), `interface` and
`local_path_dir`, and optionally `gpu`, `ssh_user` and `ssh_key`. Each node SHALL be named after
the hostname read over SSH.

#### Scenario: Two nodes
- **WHEN** the file lists `192.0.2.10` as `controlplane+worker` and `192.0.2.11` as `worker`
- **THEN** the inventory has the first as manager and leader and the second in `nodes`, each named after its hostname

### Requirement: The nodes file is checked before anything runs
The script SHALL refuse an invalid nodes file before the playbook runs, naming the faulty entry:
exactly one node is `controlplane+worker` and it comes first; hosts are unique IPv4 addresses;
interfaces are valid names; paths are absolute; hostnames are valid, unique node names. With
more than one node it SHALL refuse `-c calico`, whose BGP and IP-in-IP traffic the host
firewall does not let across nodes.

#### Scenario: No control plane first
- **WHEN** the first entry is a `worker`, or two entries are `controlplane+worker`
- **THEN** the script names the problem and exits before the playbook runs

#### Scenario: Calico on two nodes
- **WHEN** the nodes file lists two nodes and `-c calico` is given
- **THEN** the script names the plugin and exits before the playbook runs

#### Scenario: Duplicate hostname
- **WHEN** two hosts report the same hostname
- **THEN** the script names both hosts and exits before the playbook runs

### Requirement: The single-host flags remain a one-node shortcut
Without `--nodes-file`, the single-host flags (`--host-ip`, `--ingress-interface`,
`--local-path-dir`, `--ssh-user`, `--ssh-key`, `--gpu`) SHALL build a one-node cluster as
before. Giving `--nodes-file` together with any of them SHALL be refused.

#### Scenario: Today's flags
- **WHEN** the operator runs with `--host-ip` and the other single-host flags and no nodes file
- **THEN** the inventory names the same node, address, user and key as before this change, and the roles get the same interface, volume directory and GPU switch

#### Scenario: Both forms
- **WHEN** `--nodes-file` and `--host-ip` are both given
- **THEN** the script says they exclude each other and exits

### Requirement: A node is added with --add-node
`deploy-to-baremetal --nodes-file <path> --add-node <host>` SHALL check, before the playbook
runs, that `<host>` is a worker of the file and that the host is not already a Kubernetes node
(no `/etc/kubernetes/kubelet.conf`, refused too when that cannot be checked), then run the full
playbook; `--ansible-tags` SHALL be refused with it.

#### Scenario: New worker
- **WHEN** `--add-node 192.0.2.11` names a worker of the file that never joined a cluster
- **THEN** the full playbook runs and the host joins as a worker

#### Scenario: Tag-scoped add
- **WHEN** `--add-node` is given with `--ansible-tags worker`
- **THEN** the script says the whole playbook must run and exits

#### Scenario: Unknown or joined host
- **WHEN** the host is not in the file, or already has `/etc/kubernetes/kubelet.conf`
- **THEN** the script says so and exits before the playbook runs

## MODIFIED Requirements

### Requirement: The external network holds the host and ingress addresses
`deploy-to-baremetal` SHALL refuse, before the playbook runs, a `--nat-external-cidr` that does
not contain the ingress address and the address of every node: the NAT gateways reach the
external network through the interface of the node they run on.

#### Scenario: A network the host is not on
- **WHEN** `--nat-external-cidr 198.51.100.0/24` is given while the host is at `192.0.2.10`
- **THEN** the script names the address outside the CIDR and exits before the playbook runs

#### Scenario: A subnet holding both addresses
- **WHEN** the CIDR contains the host address and the ingress address
- **THEN** the check passes

#### Scenario: A worker outside the network
- **WHEN** the nodes file has a worker at `198.51.100.5` and the CIDR is `192.0.2.0/24`
- **THEN** the script names the worker's address and exits before the playbook runs

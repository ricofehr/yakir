# Spec Delta

## Purpose

Holds the CIS Kubernetes Benchmark settings yakir applies to the control plane and the kubelet
it installs, and the kube-bench report that checks them on every run.

## ADDED Requirements

### Requirement: etcd runs as a dedicated non-root user
On every manager of a freshly installed cluster, etcd SHALL run as the UID and GID of a system
user and group named `etcd`, and its data directory SHALL be owned `etcd:etcd` with mode 0700.
The user SHALL have no login shell. An existing `etcd` account SHALL be reused untouched when it
is a system account without a login shell; otherwise the run SHALL fail before kubeadm runs.

#### Scenario: Fresh single-node install
- **WHEN** the playbook installs a new cluster on one host
- **THEN** the etcd container runs as the `etcd` user's UID and GID, `/var/lib/etcd` is owned `etcd:etcd` mode 0700, and kube-bench check 1.1.12 passes

#### Scenario: A manager joins
- **WHEN** a second manager joins the control plane
- **THEN** its etcd member starts as that host's `etcd` user and joins the cluster without restarting

#### Scenario: Existing login account named etcd
- **WHEN** the host already has an `etcd` account with a login shell or a non-system UID
- **THEN** the run fails with a message naming the account, and the account is not changed

#### Scenario: Replay on the same cluster
- **WHEN** the playbook runs again on an installed cluster
- **THEN** nothing about etcd changes and etcd is not restarted

### Requirement: etcd serves with its own copies of its certificates
etcd SHALL read its serving and peer certificates and keys from copies outside kubeadm's PKI
directory, owned by the `etcd` user with mode 0600, present before etcd first starts and copied
again whenever kubeadm rewrites the originals. Every file under kubeadm's PKI directory SHALL stay
owned `root:root`.

#### Scenario: Certificates before the first start
- **WHEN** etcd's static pod starts for the first time on a manager
- **THEN** its copies already exist and are owned by `etcd`, so it starts without a crash loop

#### Scenario: PKI directory stays root's
- **WHEN** kube-bench runs on a manager of a fresh install
- **THEN** check 1.1.19 (PKI directory and file ownership `root:root`) passes

#### Scenario: Certificate renewal
- **WHEN** an operator renews etcd's certificates with kubeadm
- **THEN** etcd's copies are replaced by the renewed files without operator action or etcd restart,
  at the latest within an hour, even when several files are renewed together

### Requirement: Control-plane profiling is disabled
The API server, the controller manager and the scheduler of a freshly installed cluster SHALL
run with `--profiling=false`, on every manager.

#### Scenario: Benchmark checks
- **WHEN** kube-bench runs on a manager of a fresh install
- **THEN** the profiling checks of the API server, controller manager and scheduler pass

### Requirement: The API server verifies kubelet serving certificates
The API server of a freshly installed cluster SHALL verify every kubelet's serving certificate
against the cluster CA, and kubelets SHALL serve with certificates signed by that CA.

#### Scenario: Logs and exec over verified TLS
- **WHEN** an operator runs `kubectl logs` or `kubectl exec` on a pod of any node
- **THEN** the API server connects to that node's kubelet over TLS verified against the cluster CA and the command succeeds

#### Scenario: Benchmark check
- **WHEN** kube-bench runs on a manager of a fresh install
- **THEN** check 1.2.5 passes

### Requirement: Kubelet serving CSRs are approved only for the inventory's nodes
A controller SHALL approve a kubelet serving CSR, at install and at every renewal, only when it
is requested by the node it names, that node is in the inventory, and every IP address in it is
one of the inventory's node addresses. Other kubelet serving CSRs SHALL NOT be approved. No task
SHALL approve CSRs without checking them. The API server SHALL refuse a kubelet serving CSR from
any identity but an inventory node's. The controller SHALL run on control-plane nodes only.

#### Scenario: Node joins
- **WHEN** a node in the inventory joins and requests its serving certificate
- **THEN** the CSR is approved and issued without operator action

#### Scenario: Renewal
- **WHEN** a kubelet requests a new serving certificate before the old one expires
- **THEN** the CSR is approved without operator action

#### Scenario: Unexpected address
- **WHEN** a kubelet serving CSR carries an IP address that is not an inventory node address
- **THEN** it is not approved

#### Scenario: Requester outside the inventory
- **WHEN** an identity other than `system:node:<inventory node name>` creates a kubelet serving CSR
- **THEN** the API server refuses it

#### Scenario: Placement
- **WHEN** the cluster has workers
- **THEN** no controller pod runs on a worker

### Requirement: The install proves the API server reaches every kubelet
After the CSR approver is installed, the run SHALL wait until the API server reaches every
node's kubelet through the node proxy over verified TLS, and fail if a node stays unreachable.

#### Scenario: Every node reachable
- **WHEN** every node has an issued serving certificate
- **THEN** the run continues

#### Scenario: A node never gets its certificate
- **WHEN** a node's kubelet is still unreachable over verified TLS at the end of the wait
- **THEN** the run fails and names that node

### Requirement: Kubelet unit and configuration files are mode 0600
On every node, the kubelet's systemd unit, kubeadm's kubelet drop-in and
`/var/lib/kubelet/config.yaml` SHALL be mode 0600 and owned by root. The unit files' mode SHALL
survive an upgrade of the package that ships them.

#### Scenario: Benchmark checks
- **WHEN** kube-bench runs on a node
- **THEN** checks 4.1.1 and 4.1.9 pass

#### Scenario: Package upgrade
- **WHEN** the kubelet or kubeadm package is upgraded
- **THEN** the unit file and the drop-in are still mode 0600

#### Scenario: Running cluster
- **WHEN** the playbook replays on a cluster installed before this change
- **THEN** the files become mode 0600 without restarting the kubelet

### Requirement: The kube-bench run uses the configured benchmark and shows its failures
The bench role SHALL run the CIS benchmark version configured in the group variables, and print
the run's failed checks and totals. A failed check SHALL NOT fail the play; the full report
SHALL still be saved on the host.

#### Scenario: Run with failures
- **WHEN** the bench role runs and kube-bench reports failed checks
- **THEN** the play output lists each `[FAIL]` line and the totals, and the play continues

#### Scenario: Benchmark version
- **WHEN** the group variables set the CIS version to 1.12
- **THEN** kube-bench runs with `--benchmark cis-1.12`

# baremetal-deployment Specification

## Purpose
Installs yakir as a single all-in-one Kubernetes node on an existing Ubuntu host, without
provisioning VMs and without breaking the services the host already runs.

## Requirements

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

### Requirement: The node keeps the host's hostname
The inventory host and the Kubernetes node SHALL be named after the target's current
hostname, and the deployment SHALL NOT change that hostname.

#### Scenario: Hostname read from the host
- **WHEN** the target's hostname is `server1`
- **THEN** the node registers as `server1` and `hostname` still returns `server1` after the run

### Requirement: The host's accounts and client settings are left alone
On bare metal the deployment SHALL NOT change the timezone, the login user's shell or
password, the sudoers file, or the global SSH client configuration.

#### Scenario: Login user after the run
- **WHEN** the login user's shell is zsh and it has a password
- **THEN** after the run its shell is still zsh, its password still works, and `/etc/ssh/ssh_config` and `/etc/sudoers` are unchanged

### Requirement: Addresses are checked before anything runs
The script SHALL refuse a `--host-ip` or `--ingress-ip` that is not an IPv4 address, an
ingress address equal to the host address, and an `--ingress-allow-cidrs` entry that is
not an IPv4 CIDR. It exits before the playbook runs.

#### Scenario: Malformed address
- **WHEN** `--ingress-ip 192.0.2.300` is given
- **THEN** the script names the value and exits without running the playbook

#### Scenario: Same address twice
- **WHEN** `--ingress-ip` equals `--host-ip`
- **THEN** the script says the ingress address must be a second address and exits

### Requirement: Defaults are documentation values
Without flags, every address default SHALL be an RFC 5737 documentation address and the
local-path directory SHALL be `/opt/k8s-pvs`.

#### Scenario: Help output
- **WHEN** an operator runs `deploy-to-baremetal -h`
- **THEN** the defaults shown are in `192.0.2.0/24` and `/opt/k8s-pvs`, and no sizing is listed

### Requirement: The ingress address is added without disrupting the interface
The deployment SHALL configure the ingress address on the given interface persistently,
alongside the existing addresses, without restarting the interface or the links attached
to it. A re-run SHALL change nothing.

#### Scenario: First run
- **WHEN** the address is not yet on the interface
- **THEN** it is present after the run, survives a reboot, and the host address never stops answering

#### Scenario: Missing interface
- **WHEN** `--ingress-interface` names an interface the host does not have
- **THEN** the run fails before changing the network configuration

#### Scenario: Address used by another machine
- **WHEN** the ingress address answers on the network but is not configured on the host
- **THEN** the run fails before changing anything and names the address

### Requirement: The ingress address carries the API and the ingress ports
The Kubernetes API endpoint SHALL be the ingress address on the API port, and HAProxy SHALL
listen on ports 80 and 443 of the ingress address only. No virtual-IP failover is
deployed.

#### Scenario: Web server on the host address
- **WHEN** another web server listens on the host address port 443
- **THEN** HAProxy serves port 443 of the ingress address and the other web server is unaffected

#### Scenario: Port held on all addresses
- **WHEN** a process other than HAProxy listens on `0.0.0.0:443`
- **THEN** the run fails before installing HAProxy and names the port and the process

#### Scenario: kubeconfig
- **WHEN** the admin kubeconfig is used from another machine
- **THEN** it reaches the API at the ingress address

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

### Requirement: The local-path directory must be a dedicated mount
The run SHALL fail before installing the storage provisioner when the configured
directory is not a mountpoint.

#### Scenario: Directory on the root filesystem
- **WHEN** `/opt/k8s-pvs` exists but is not a mountpoint
- **THEN** the run fails and says the directory must be a mounted filesystem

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

### Requirement: Pod addresses stay inside the opened range
On bare metal every CNI plugin SHALL give pods addresses from the cluster's pod CIDR
(`global_k8s_pod_cidr`), and the host firewall SHALL admit that same range.

#### Scenario: Cilium on bare metal
- **WHEN** the deployment runs with Cilium
- **THEN** every pod address is inside `global_k8s_pod_cidr`
- **AND** the ufw pod rules name that range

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

### Requirement: Host services outweigh pods for CPU
On bare metal the host's system and user slices SHALL get a configurable CPU weight above
the weight the kubelet gives the pods' cgroup, so host services win CPU contention. No
hard CPU cap is placed on pods.

#### Scenario: CPU contention
- **WHEN** pods and a host service both saturate the CPU
- **THEN** the host service gets the larger share according to the configured weight

### Requirement: Memory and CPU are reserved for the host
On bare metal the kubelet SHALL reserve a configurable amount of memory and CPU for the
host, cap the pods' cgroup as a group at node capacity minus that reserve, and evict pods
before allocatable memory is exhausted. Host processes are not limited by the reserve.

#### Scenario: Pods exceed the cap
- **WHEN** pods together try to use more memory than capacity minus the reserve
- **THEN** pod processes are OOM-killed or evicted and host services keep running

#### Scenario: Memory pressure
- **WHEN** pod memory use approaches the node's allocatable memory
- **THEN** the kubelet evicts pods before the host's reserved memory is consumed

### Requirement: Package sources are added without apt-key

The roles SHALL add third-party package repositories (cri-o, Helm, Kubernetes) by writing their
signing key into a dedicated keyring that the repository line names with `signed-by`, and
SHALL NOT call `apt-key`, so that the deployment runs on Ubuntu releases that no longer ship
it. Only the primary key whose fingerprint is pinned in the role's defaults SHALL reach the
keyring, whatever else the download holds, and the keyring SHALL follow the content of that
key as upstream publishes it.

#### Scenario: Host without apt-key

- **WHEN** the deployment runs on a host where `apt-key` is not installed
- **THEN** the cri-o, Helm and Kubernetes repositories are added and their packages install

#### Scenario: Replay on a host that already has the keyrings

- **WHEN** the deployment runs again on a host whose keyrings exist and the upstream keys have
  not changed
- **THEN** the keyring files are not rewritten and the repository lines do not change

#### Scenario: Upstream publishes a new cri-o key

- **WHEN** the cri-o key served upstream differs from the one last downloaded but keeps its
  fingerprint (an extended expiry)
- **THEN** the cri-o keyring is rebuilt from it, so apt does not keep an expired key

#### Scenario: Upstream publishes a new Kubernetes or Helm key

- **WHEN** the Kubernetes or Helm key served upstream differs from the one last downloaded
  but keeps its fingerprint (an extended expiry)
- **THEN** that keyring is rebuilt from it, so apt does not keep an expired key

#### Scenario: Unexpected key

- **WHEN** a key URL serves a key without the pinned fingerprint
- **THEN** the run fails with a message naming the URL and the expected fingerprint, and the
  keyring apt reads is not changed

#### Scenario: Download holding another key besides the pinned one

- **WHEN** a key URL serves the pinned key together with another key, or a key that carries
  the pinned key only as a subkey
- **THEN** only the pinned primary key is written into the keyring, or the run fails without
  changing it

#### Scenario: An interrupted run downloaded a new copy of a key

- **WHEN** a run stopped after downloading a new copy of a key and the next run downloads the
  same copy
- **THEN** the next run still rebuilds the keyring from it

#### Scenario: Legacy global Helm key

- **WHEN** an earlier run imported the Helm key into `/etc/apt/trusted.gpg`
- **THEN** the run deletes it from there, leaving it trusted only for the Helm repository,
  and the other keys of that file stay readable by apt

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

### Requirement: Containers can signal their own processes
On any node, including one whose kernel stacks the container's AppArmor profile on the
runtime's label, the processes of one container SHALL be able to signal and trace one another
under the default profile, and the default profile SHALL deny nothing cri-o's own default does
not deny.

#### Scenario: Signal between a container's processes
- **WHEN** a container started with the runtime's default profile and
  `allowPrivilegeEscalation: false` signals a child process
- **THEN** the signal is delivered and no AppArmor denial is logged

#### Scenario: PostgreSQL 18 initialises
- **WHEN** CloudNativePG bootstraps a PostgreSQL 18 cluster on the node
- **THEN** initdb completes and the cluster becomes healthy

#### Scenario: Replay
- **WHEN** the role runs again with the profile and drop-in in place
- **THEN** nothing changes and cri-o does not restart

#### Scenario: No stricter than cri-o's default
- **WHEN** a container under the default profile creates a user namespace as root
- **THEN** it succeeds, as under cri-o's built-in profile

### Requirement: The single node has room for the cluster's pods
On bare metal, the kubelet SHALL accept up to 250 pods, on a fresh install and on a node that
was built with the default limit, and the limit SHALL survive a `kubeadm upgrade`. Workloads
whose pods may not share a node SHALL roll out without needing a second node.

#### Scenario: Running node built with the default limit
- **WHEN** the deployment runs again on a bare-metal node whose kubelet allows 110 pods
- **THEN** the node reports a capacity of 250 pods and kubeadm's `kubelet-config` says the same

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** nothing changes and the kubelet is not restarted

#### Scenario: Loki gateway restart
- **WHEN** the Loki gateway Deployment is restarted on a single-node cluster
- **THEN** the new pod replaces the old one without staying Pending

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

### Requirement: The host firewall admits cluster traffic, the API only from allowed networks
When ufw is active, the deployment SHALL allow traffic from the pod network to the host's
cluster ports (a configurable list) and out through the host, refuse pod source addresses
arriving from the network, open ports 80 and 443 on the ingress address to anywhere, and
the API port on the ingress address to the configured source networks only, with no other
path to the ingress through NodePorts. Rules already in place SHALL be kept.

#### Scenario: Pods reach the API
- **WHEN** ufw denies incoming traffic by default
- **THEN** CoreDNS and the other pods reach the API server through the service address

#### Scenario: kubectl from an allowed network
- **WHEN** a client in an `--ingress-allow-cidrs` network connects to the ingress address port 6443
- **THEN** the connection is accepted, and refused from any other network

#### Scenario: Ingress NodePorts
- **WHEN** a client connects to the HTTP or HTTPS ingress NodePort on any host address
- **THEN** nothing answers: the NodePorts listen on the loopback only

#### Scenario: Host service closed to pods
- **WHEN** a pod connects to a host port outside the configured list
- **THEN** ufw refuses it

#### Scenario: ufw inactive
- **WHEN** ufw is not active on the host
- **THEN** no firewall rule is added

### Requirement: A pod cannot exhaust the node's processes
The kubelet SHALL limit every pod to `k8s_pod_pids_limit` processes and threads (default 4096),
on a fresh install and on a running node, and the limit SHALL survive a `kubeadm upgrade`. Pods
created before the limit was set keep none until they are recreated.

#### Scenario: Running node without a limit
- **WHEN** `deploy-to-baremetal --ansible-tags kubelet-limits` runs on a node whose kubelet has no
  `podPidsLimit`
- **THEN** `/var/lib/kubelet/config.yaml` and kubeadm's `kubelet-config` both say
  `podPidsLimit: 4096`, the kubelet is restarted once, and a new pod's `pids.max` reads 4096

#### Scenario: Fork bomb in a pod
- **WHEN** a process in a pod keeps forking
- **THEN** its forks fail at the limit and the node and its other pods keep running

#### Scenario: Replay
- **WHEN** it runs again with the limit in place
- **THEN** nothing changes and the kubelet is not restarted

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

### Requirement: Host prerequisites are in place before apt and sysctl changes
The deployment SHALL rebuild the cri-o, Kubernetes and Helm keyrings from the keys upstream
serves, with the same pinned-fingerprint checks, before any task of the run updates the apt
cache, so that a key whose expiry upstream extended never stops a replay before the task that
would refresh it. It SHALL load `br_netfilter` before any task reloads the sysctl settings, and
make it load at every boot.

#### Scenario: Replay with an expired Kubernetes key
- **WHEN** the Kubernetes keyring on the host holds an expired key, upstream serves the same
  fingerprint with a later expiry, and the deployment runs
- **THEN** the keyring is rebuilt before the first apt cache update, and the run continues past it

#### Scenario: Replay with unchanged keys
- **WHEN** the deployment runs again and no upstream key changed
- **THEN** no keyring task reports a change

#### Scenario: Replay after a reboot
- **WHEN** the host rebooted since the last run and the deployment runs again
- **THEN** `br_netfilter` is loaded (at boot, from `/etc/modules-load.d`) before any sysctl task,
  and no sysctl reload fails on the `net.bridge` settings

#### Scenario: Fresh host
- **WHEN** the deployment runs on a host without these repositories
- **THEN** the keyrings are written early and the repositories are added later by their roles,
  as before

### Requirement: Port 80 serves ACME challenges and redirects the rest to https
HAProxy SHALL forward a `GET` or `HEAD` request to port 80 of the ingress address whose path is
exactly `/.well-known/acme-challenge/` followed by one base64url token to the ingress controller
unchanged. It SHALL answer every other
request to port 80 itself with a `301` redirect to the same host, path and query over `https`.
Port 443 SHALL stay a TCP passthrough to the ingress controller.

#### Scenario: Let's Encrypt HTTP-01 challenge
- **WHEN** a client requests `http://app.example.com/.well-known/acme-challenge/<token>` on the ingress address
- **THEN** the request reaches the ingress controller with its host and path, and the solver's answer is returned without a redirect

#### Scenario: Any other plain HTTP request
- **WHEN** a client requests `http://app.example.com/some/path?x=1` on the ingress address
- **THEN** HAProxy answers `301` with `Location: https://app.example.com/some/path?x=1`, and the ingress controller sees no request

#### Scenario: Path that only starts like a challenge
- **WHEN** the path starts with `/.well-known/acme-challenge/` but is not one token after it (`../` segments, encoded dots, extra slashes, a sub-path)
- **THEN** HAProxy answers the `301` redirect, and the ingress controller, which would normalise such a path and route it to another application, sees no request

#### Scenario: HTTPS unchanged
- **WHEN** a client connects to port 443 of the ingress address
- **THEN** the TLS session is passed through to the ingress controller as before

#### Scenario: Broken configuration
- **WHEN** the rendered configuration fails `haproxy -c`
- **THEN** the run fails and the running HAProxy keeps its previous configuration

### Requirement: The deployment's sysctls survive a reboot
Every sysctl the deployment sets SHALL live in a `60-yakir-*.conf` file under
`/etc/sysctl.d/`, which the host applies at every boot. The deployment SHALL leave none of
its own lines in `/etc/sysctl.conf`. It SHALL remove there only the lines with exactly the
key and value it wrote, never a line with another value, and keep a backup of the file.

#### Scenario: Bridge settings after a reboot
- **WHEN** the host reboots after a deployment
- **THEN** `net.bridge.bridge-nf-call-iptables` and `net.bridge.bridge-nf-call-ip6tables` read 1,
  from `/etc/sysctl.d/60-yakir-bridge.conf`, before any replay

#### Scenario: Host upgraded from an earlier version
- **WHEN** the deployment runs on a host whose `/etc/sysctl.conf` holds the lines an earlier
  version wrote
- **THEN** those lines are gone afterwards, and the same values are in the `60-yakir-*.conf` files

#### Scenario: Owner's own value
- **WHEN** `/etc/sysctl.conf` holds a line of the host's owner for a key the deployment sets,
  with another value
- **THEN** that line is kept

#### Scenario: Replay
- **WHEN** the deployment runs again on a host where it already ran with this change
- **THEN** no sysctl task reports a change

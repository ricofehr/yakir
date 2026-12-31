[![Linter Status](https://github.com/ricofehr/yakir/workflows/Linter/badge.svg)](https://github.com/ricofehr/yakir/actions?workflow=Linter)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](https://raw.githubusercontent.com/ricofehr/yakir/main/LICENSE)

# Yakir - Yet Another Kubernetes Installation Repository

A base Kubernetes install, with kubeadm, straight on existing Ubuntu hosts (tested on
Noble and later): no VM, nothing provisioned (see [Bare-metal deployment](#bare-metal-deployment)).

- The hosts keep their identity, their accounts and the services they already run; the
  cluster takes what they leave.
- Needs a second address on the host's network and a dedicated filesystem for volumes.
- The Vagrant and Terraform/libvirt VM paths were removed in v2.0.0: v1.24.0 is the last
  release that carries them.

## Repository structure

```
yakir/
+--ansible/                 Root folder for ansible IaC deployment stack
    +---group_vars/         An Higher variables scope, which overrides defaults/main.yml roles definition
        +---all/
            +---global      Includes all global and transversal variables of the deployment
            +---topology    The cluster's managers and workers, read from the inventory groups
    +---collections/        Folder where collections are downloaded from ansible-galaxy command
    +---roles/              Ansible roles folder
        +---backup              Deploy velero chart helm, install velero cli command on manager1, and configure a daily backup which post on external S3 bucket
        +---baremetal_host      Checks the shared host, adds the ingress address, opens ufw for the cluster, raises the host slices' CPU weight
        +---base                Prerequisites for the Linux OS : locale, swap usage, system packages
        +---bench               Launch, display, and save a kube-bench analysis
        +---cert_manager        Deploy certificate-manager helm chart and define Issuers for both letsencrypt and autosigned type
        +---cni                 Manage network plugins for Kubernetes : Flannel, Cilium, Calico
        +---csr_approver        Deploy kubelet-csr-approver, which approves the kubelets' serving certificates for the inventory's nodes, and check the API server reaches every kubelet over verified TLS
        +---crio                Manage container engine installation and the default AppArmor profile of containers
        +---csi                 Deploy local-path, the default StorageClass
        +---falco               Deploy Falco on every node and its k8saudit source on the control plane, alerting through Alertmanager
        +---gitops              Deploy Argo CD and the CloudNativePG operator, and register the ai-factory root application (skipped unless --gitops-repo is set)
        +---haproxy             Install and configure haproxy on the control plane : expose 80/443 on the ingress address, pass 443 through to the ingress controller, and on 80 forward only ACME challenges and redirect the rest to https
        +---helm                Install helm command and add global helm repositories
        +---host_audit          Install auditd with yakir's rules on every host, with log rotation
        +---host_prerequisites  Before anything touches apt or sysctl: load br_netfilter (now and at boot), and rebuild the cri-o, Kubernetes and Helm keyrings from upstream, so neither blocks a replay
        +---ingress             Deploy the traefik ingress controller on Kubernetes
        +---internal_repos      Configure internal repositories for pypi and apt mirroring requirements
        +---k8s                 Install and configure a Kubernetes deployment with Kubeadm
        +---linux_hardening     Apply hardening rules for linux kernel, pam logins, and ssh, all safe for a shared host
        +---logcollect          Deploy loki and fluentbit helm charts, and configure fluentbit to ship kubernetes logs and the audit logs to loki (browsed from the grafana deployed by the monitoring role)
        +---monitoring          Deploy prometheus and grafana helm charts, and import grafana dashboard for kubernetes metrics
        +---opa                 Install Gatekeeper and define some open policy rules
        +---postinstall         Some validations and post-config topics after Kubernetes deployment
        +---reflector           Deploy emberstack reflector, which mirrors an annotated configmap or secret into the other namespaces that need it
        +---reloader            Deploy stakater reloader, which rolls the annotated workloads when a configmap or a secret they reference changes
        +---tracing             Deploy tempo, the OpenTelemetry collector and operator, and link traces to the loki logs and prometheus metrics in grafana
    +---baremetalinventory  File created by the deployment script : used by ansible-playbook to scope the infra
    +---requirements.yml    Collections dependencies, to install in collections folder (ansible-galaxy command is executed by the deployment script)
deploy-lib.sh               Address checks of deploy-to-baremetal
deploy-to-baremetal         Script for installation on an existing Ubuntu host (See options below on this page)
requirements.txt            Python requirements for ansible installation
```

## Components

| Name | Version | Description |
|------|---------|-------------|
| Kubernetes | v1.35.2 | Container Orchestrator |
| Crio | v1.35 | Container Runtime |
| Cilium | v1.19.1 | CNI Plugin (set this one with "-c cilium") |
| Calico | v3.31.4 | CNI Plugin (set this one with "-c calico") |
| Flannel | v0.28.1 | CNI Plugin (set this one with "-c flannel") |
| Getekeeper | v3.21.1 | Apply OpenPolicyAgent rules |
| local-path | v0.0.38 | Default StorageClass: volumes as directories of a dedicated filesystem of the node |
| Cert Manager | v1.19.4 | Generate SSL certs for ingress object with auto-signed CA or lets-encrypt (set with bash parameter) |
| Ingress Controller | v3.6.7 | Traefik Ingress Controller |
| Fluentbit | v4.2.3 | Cluster Log collector service |
| Loki | v3.6.11 | Cluster Log storage, queried from Grafana (no dedicated UI) |
| Prometheus | v3.10.0 | Cluster Monitoring metrics storage |
| Grafana | v12.3.1 | Cluster Monitoring metrics visualization |
| Tempo | v3.1.1 | Cluster trace storage, queried from Grafana |
| OpenTelemetry Collector | v0.163.2 | Cluster OTLP endpoint routing traces, metrics and logs to Tempo, Prometheus and Loki |
| OpenTelemetry Operator | v0.162.0 | Auto-instrumentation of the pods that opt in through an Instrumentation resource |
| Velero | v1.18.0 | Cluster Backup service, set a complete daily backup on external S3 service |
| Kube-bench | v0.15.0 | Install kube-bench on first manager node, run the CIS 1.12 benchmark on each playbook execution, and show its failed checks |
| kubelet-csr-approver | v1.2.16 | Approve the kubelets' serving certificate requests, only for the inventory's nodes and addresses |
| Reloader | v1.4.22 | Restart the annotated workloads when a ConfigMap or a Secret they reference changes |
| Reflector | v10.0.65 | Mirror an annotated ConfigMap or Secret into other namespaces, and keep the copies in step |
| Argo CD | v3.5.3 | GitOps controller reconciling the ai-factory applications (deployed only with --gitops-repo) |
| CloudNativePG | v1.30.0 | PostgreSQL operator backing the ai-factory applications (deployed only with --gitops-repo) |
| Kube-OVN | v1.17.2 | Secondary pod networks (VPCs, NAT gateways) next to the primary CNI (deployed only with --cloud-in-k8s) |
| Multus | v4.3.2 | CNI meta-plugin attaching pods to those networks (deployed only with --cloud-in-k8s) |
| CDI | v1.67.0 | Imports disk images into persistent volumes (deployed only with --cloud-in-k8s) |
| KubeVirt | v1.10.0 | Runs virtual machines on the workers (deployed only with --cloud-in-k8s) |
| AMD GPU DRA driver | v1.1.0 | Publishes the node's AMD GPUs as DRA devices of the gpu.amd.com DeviceClass (deployed only with --gpu) |
| Falco | v0.45.2 | Runtime security: shells, outbound connections and writes in containers, kubectl exec and attach, alerting through Alertmanager |
| auditd | distribution | Host audit trail: changes to identity, sudo, sshd, Kubernetes and cron files, and root commands run by people |

## Where pods get their addresses

`global_k8s_pod_cidr` (default `10.244.0.0/16`) is kubeadm's `podSubnet`, Calico's IP pool,
Flannel's network and, on a fresh install, Cilium's `cluster-pool` IPAM, a `/24` per node.

Cilium forbids changing its pool, or the size it cuts it into, while it runs: every pod
would be re-addressed. So the `cni` role reads the pool a running Cilium allocates from and
hands it back unchanged, saying so when it is not the pod CIDR. It fails rather than guess
when Cilium is deployed (agents running, or a pool on record) but that pool cannot be read. Clusters built with Cilium
before the pool was pinned allocate from the chart's default, `10.0.0.0/8`, and keep it
until they are rebuilt. Check with:

```bash
kubectl -n kube-cilium get configmap cilium-config -o jsonpath='{.data.cluster-pool-ipv4-cidr}'
```

### Pod MTU

The `cni` role hands Cilium the MTU of the network under the pods, `cni_cilium_mtu`, by default
the MTU of the default-route interface of the host it runs from. Cilium subtracts its tunnel
overhead itself, from the pods' routes: on a 1500 uplink, a VXLAN pod's `eth0` has 1500 and
its routes `mtu 1450`, which sets the TCP MSS it advertises. Left to itself, Cilium finds no native
device on a node whose uplink is a Linux bridge (the bare-metal setup), falls back to the
loopback and gives pods an MTU of 65520: some remote hosts then stall a transfer after its
first packets. Set `cni_cilium_mtu` in `ansible/group_vars/leader/cni`
when the uplink is not the default-route interface, or when every node does not share its MTU.

The agents read the MTU at start. The role records the value on their pod template and
restarts them, node by node, when it changes: once on a cluster built before the value was
recorded, and once right after a fresh install. Running pods keep the MTU they were created
with: after a run that changed it, restart every workload (or reboot the node), so old and
new pods do not mix.
Check with:

```bash
kubectl -n kube-cilium get configmap cilium-config -o jsonpath='{.data.mtu}'
```

## Bare-metal deployment

`deploy-to-baremetal` installs the cluster straight on existing Ubuntu hosts: one node that is
control plane and worker at once, and any number of workers. Nothing is provisioned: each host
keeps its hostname, its accounts and the services it already runs, and the cluster takes what
they leave. The nodes come from a [nodes file](#nodes-file-and-adding-a-node), or, without one,
from the single-host flags (`--host-ip`, `--ingress-interface`, `--local-path-dir`,
`--ssh-user`, `--ssh-key`, `--gpu`) as a one-node cluster. The script writes the inventory
groups (`managers`, `nodes`) from them; the control-plane node alone takes the ingress
address, its firewall rules, HAProxy and the API.

What the install does on the host:

- **Addresses**: a second address of the control plane's network, `--ingress-ip`, is added to
  its interface (`--ingress-interface`, or `interface` in the nodes file): live with `ip addr add`, and persistently as a `/32` in
  `/etc/netplan/60-yakir-ingress.yaml` (rendered with `netplan generate`; never `netplan
  apply` or a networkd reload, which may re-create or reconfigure the link and restart its
  DHCP client). It is the Kubernetes API endpoint and HAProxy's listen address for 80 and
  443. The host's main address stays with the services already on it.
  The ingress NodePorts answer on the loopback only, where HAProxy reaches them, so nothing
  gets past the firewall rules below through them.
- **Storage**: [local-path](https://github.com/rancher/local-path-provisioner), the default
  StorageClass, keeps volumes as directories under each node's `--local-path-dir` (default
  `/opt/k8s-pvs`; `local_path_dir` per node in the nodes file), which must be a mounted
  filesystem; a volume lives on the node it was first used on; its root is made `root:root 0700`, as every volume
  directory under it is world-writable. Monitoring, logs and traces use it too. With `--cloud-in-k8s`, CDI's StorageProfile is local-path's
  (`ReadWriteOnce` Filesystem, volumes cloned by copy), so machines cannot live-migrate.
- **Scheduling**: the `controlplane+worker` node carries no `NoSchedule` taint, with or without
  workers; the taint is removed again on every run, so a worker joining evicts nothing.
- **Components**: monitoring, log collection and tracing are always deployed.
- **CPU and memory**: the kubelet reserves 2 CPU and 8Gi for the host (`systemReserved`):
  the pods' cgroup is capped as a group at capacity minus that, and pods are evicted before
  the host's share is touched. Host processes are not capped. For CPU there is no cap, only
  weight: the kubelet gives the pods' slice a weight sized from allocatable CPU (about 1000
  for 24 allocatable cores), so `system.slice` and `user.slice` get `CPUWeight=2000`. Under
  contention the host's services win about 2:1; idle CPU stays available to pods.
- **Host-safe roles**: `base` leaves the hostname, timezone, the login user's shell,
  password and sudoers, and the global SSH client configuration alone. `k8s` only adds the
  `control-plane` line to `/etc/hosts`, and backs up `~/.kube/config` before replacing it
  with the cluster's admin kubeconfig. `linux_hardening` changes no grub setting, interface
  name or reboot; SSH hardening as a drop-in
  (`/etc/ssh/sshd_config.d/10-yakir.conf`) that keeps forwarding and the host's listen
  addresses, checked with `sshd -T` to refuse passwords and root logins (removed again if
  another file overrides it); IPv6 and its autoconfiguration stay on, `pid_max` stays the
  kernel's, and reverse-path filtering is loose on the host's interfaces (`conf.all` is 0 with
  Cilium, which needs it). Every sysctl the deployment sets lives in `/etc/sysctl.d/60-yakir-*.conf`,
  applied at every boot (recent Ubuntu no longer reads `/etc/sysctl.conf`); the lines earlier
  versions wrote there are removed (exact key and value only, the file backed up beside it). sudo and su are not restricted to a `wheel`
  group (Ubuntu has none), and the host keeps its own password hashing. A
  PAM rule is written only where the host ships its module, under its own `YAKIR` marker.
  No `AllowUsers`, `Match` block, listen address or port is set, and the host's SSH firewall
  rules are left alone: key logins that worked before keep working.
- **Still applied to the host**: swap is turned off and its `/etc/fstab`
  lines removed (the kubelet needs it), and the `kubernetes` Python package is installed
  with pip into the SSH user's `~/.local`.
- **Firewall**: when ufw is active, rules are added (never reset): pods
  (`global_k8s_pod_cidr`, plus Kube-OVN's join network with `--cloud-in-k8s`) reach the host's
  ports 6443, 10250, 9100, 80 and 443 only (`baremetal_host_pod_ports`) and go out through
  it; pod source addresses arriving on the node's interface are refused first; 80/443 on the
  ingress address are open to everyone, 6443 on the ingress address to
  `--ingress-allow-cidrs` only. With several nodes, each admits from the other nodes' own
  addresses only (comment `yakir nodes`): 10250/tcp (kubelet), 4240/tcp (Cilium health),
  9100/tcp (node-exporter), 8472/udp (VXLAN), and on the control plane 6443/tcp; with
  `--cloud-in-k8s` also 6081/udp (Geneve), and on the control plane 6641-6644/tcp (OVN
  databases). Pod traffic reaches another node masqueraded to its node's address, so each node
  refuses, while its source is still a pod address, pods to the other nodes on those of these
  ports that are not in `baremetal_host_pod_ports`. SSH rules stay the owner's. Every CNI plugin takes pod addresses from that range on a
  fresh install (see [where pods get their addresses](#where-pods-get-their-addresses)).
- **No `kubectl proxy` service**: its unauthenticated cluster-admin endpoint on the loopback
  would be open to every local process of a shared host. Use the admin kubeconfig.

### Prerequisites

- Ubuntu with netplan rendered by systemd-networkd on every node, and the control plane's
  interface (a bridge or an ethernet) described in netplan.
- A free address of the same network for `--ingress-ip`. The run checks nothing answers on
  it.
- On every node, a filesystem dedicated to the cluster's volumes, mounted at its
  `local_path_dir` from `/etc/fstab`. The run refuses a plain directory of the root filesystem.
- Ports 80, 443 and 6443 free on the ingress address: a web server already on the host
  must listen on the host's own address (`listen 192.0.2.10:443`), not on every address. An
  IPv6-only listener (`[::]:443`, nginx's default `ipv6only=on`) is fine. The run names any
  process in the way before changing anything.
- An SSH user with sudo rights on every node. Add `--ask-become-pass` if its sudo asks for a
  password (the same one on every node).
- Keep `--apt-repository-mirror` off on a host using deb822 sources: that option rewrites
  `/etc/apt/sources.list`.

### Options

```
Usage: ./deploy-to-baremetal [options]
Installs yakir on existing Ubuntu hosts: one control-plane node that also runs workloads, and any workers.
-h                                this is some help text.
--nodes-file xxxx                 YAML file listing the nodes (see the README); without it, the flags marked (single host)
                                  describe a one-node cluster
--add-node xxxx                   with --nodes-file, add this worker of the file: refused if it is already a Kubernetes
                                  node, then the full playbook runs
--host-ip xxxx                    the host's current address, reached over SSH, default is 192.0.2.10 (single host)
--ingress-ip xxxx                 a second, free address of the same network: Kubernetes API and HAProxy (80/443),
                                  added to --ingress-interface, default is 192.0.2.250
--ingress-interface xxxx          the host interface (netplan bridge or ethernet) taking the ingress address, default is br0 (single host)
--ingress-allow-cidrs a,b         networks allowed to reach the API when ufw is active, default is 192.0.2.0/24
--local-path-dir xxxx             mounted filesystem holding the cluster's volumes (local-path), default is /opt/k8s-pvs (single host)
--ssh-user xxxx                   user Ansible connects as (sudo rights needed), default is $USER (single host)
--ssh-key xxxx                    private key for that user, default is ssh's own choice (single host)
--ask-become-pass                 prompt for the sudo password, when the user's sudo asks for one
-c xxx                            CNI plugin, choices are flannel / calico / cilium, default is flannel
--ansible-path xxxx               override ansible path
--kube-domain xxxx                global kubernetes domain, default is kubernetes.local
--container-registry-mirror xxxx  container private mirror registry
--apt-repository-mirror xxxx      mirror repository URL for apt packages
--pypi-repository-mirror xxxx     mirror repository URL for pypi packages
--cert-issuer-type xxxx           Issuer for managing SSL certs, choices are my-ca-issuer (default), letsencrypt-staging, letsencrypt-prod
--backup-server xxxx              External S3 Server (MinIO / AWS S3) URL
--backup-access-key xxxx          S3 Access Key Id
--backup-access-secret xxxx       S3 Access Key Secret
--backup-region xxxx              S3 Bucket Region, default is minio
--gitops-repo xxxx                ai-factory git repository url; enables the gitops role when set
--gitops-branch xxxx              ai-factory git branch, default is main
--gitops-ssh-key xxxx             private deploy key for the ai-factory repository
--llama-api-key xxxx              api key of the llama-server backing the LLM gateway
--github-token xxxx               GitHub personal access token for the MCP gateway and context graph
--github-runners-app-id xxxx      ID of the GitHub App the ai-factory runners register with; the three
                                  --github-runners-app-* flags and --github-runners-repos enable the GitHub
                                  runner prerequisites together
--github-runners-app-installation-id xxxx
                                  ID of that App's installation
--github-runners-app-key-file xxxx
                                  file holding that App's private key (.pem)
--github-runners-repos a,b        repositories with a runner scale set, each getting a job namespace ai-gh-jobs-<name>
--factory-deployments-repo xxxx   the factory's deployments repository url (as Argo CD reads it, e.g. git@github.com:<owner>/<repo>.git);
                                  with --factory-deployments-ssh-key, enables the factory-apps project
--factory-deployments-ssh-key xxxx
                                  private half of a read-only deploy key of that repository
--factory-registry xxxx           host name of the registry the factory's builds push to: added to CoreDNS and
                                  named on Argo CD's local cluster Secret (the nodes must already resolve it)
--factory-registry-ip xxxx        the address that name resolves to, default is the control-plane node's address
--cloud-in-k8s                    install the cloud-in-k8s prerequisites (shared CNI directory, Kube-OVN, Multus, CDI, KubeVirt);
                                  once given for a cluster, give it on every later run
--nat-external-cidr xxxx          network the NAT gateways take their external addresses from: the host's own network,
                                  e.g. 192.0.2.0/24 (needs --cloud-in-k8s and the two flags below)
--nat-external-gateway xxxx       gateway of that network, e.g. 192.0.2.1
--nat-external-exclude-ips xxxx   addresses or first..last ranges of that network never given to a NAT gateway (comma separated):
                                  everything in use on it, e.g. 192.0.2.1..192.0.2.199
--reserved-pod-range xxxx         the /16 of pod addresses the cloud-in-k8s platform keeps tenant subnets off, as given in
                                  its compute.reservedRanges, e.g. 10.244.0.0/16 (needed by --cloud-in-k8s with -c cilium)
--no-pod-range-check              with --cloud-in-k8s -c cilium, skip that check instead, for nodes spanning several /16s
                                  (reserve every one of them in the platform)
--gpu                             make the node's AMD GPUs allocatable through DRA (pinned AMD DRA driver, DeviceClass
                                  gpu.amd.com) and collect their metrics; once given for a cluster, give it on every later run (single host)
--ansible-tags xxxx               only run the ansible roles with these tags (comma separated), e.g. on a live cluster
```

`--gpu` needs nothing else: the monitoring the GPU metrics go to is always deployed. See
[GPU devices (DRA)](#gpu-devices-dra). The NAT network of `--nat-external-cidr` must contain
the ingress address and every node's, and the NAT gateways attach through each node's
default-route interface.

Example
```bash
./deploy-to-baremetal -c cilium \
      --host-ip 192.0.2.10 --ingress-ip 192.0.2.250 --ingress-interface br0 \
      --ingress-allow-cidrs 192.0.2.0/24,198.51.100.0/24 \
      --kube-domain k8s.mydomain.io --cert-issuer-type letsencrypt-prod \
      --backup-server https://s3.mydomain.io \
      --backup-access-key velero --backup-access-secret xxxx \
      --gitops-repo git@github.com:me/ai-factory.git --gitops-ssh-key ~/.ssh/ai-factory
```

Roles are replayed on the live node with `--ansible-tags`. The
kubelet reservations and the NodePort addresses are read at `kubeadm init` only: changing
them afterwards needs a rebuild.

### Nodes file and adding a node

A nodes file lists the cluster's nodes: `--nodes-file nodes.yml` (ignored by git; see
[`nodes.yml.example`](nodes.yml.example)). It replaces the single-host flags, which are refused
alongside it; every other flag stays global.

```yaml
nodes:
  - host: 192.0.2.10              # reached over SSH, and the node's registered address
    role: controlplane+worker     # exactly one, first
    interface: br0                # the node's uplink; takes --ingress-ip on the control plane
    local_path_dir: /opt/k8s-pvs  # a dedicated mount holding this node's volumes
    gpu: true                     # optional, default false
  - host: 192.0.2.11
    role: worker
    interface: eth1
    local_path_dir: /srv/k8s-pvs
    ssh_user: ops                 # optional, default $USER
    ssh_key: ~/.ssh/id_ed25519    # optional, default ssh's own choice
```

The script checks the file before anything runs (one control plane, first; unique IPv4 hosts;
interface names; absolute paths), then reads each node's hostname over SSH: nodes are named
after their host, and two hosts with the same name are refused. Several control-plane nodes
are not supported.

To add a worker, list it in the file and run with `--add-node <host>` and your usual flags. The
script refuses a host that is not in the file, or that already has
`/etc/kubernetes/kubelet.conf`, then runs the whole playbook: the other nodes see no change
but the new `yakir nodes` firewall rules, the worker joins, the Cilium operator goes to two
replicas, and local-path learns the worker's directory.

```bash
./deploy-to-baremetal --nodes-file nodes.yml --add-node 192.0.2.11 <your usual flags>
kubectl get nodes -o wide
```

When the new worker has no GPU while another node has, the GPU driver's release is upgraded
with a node selector, which restarts its kubelet plugin on the GPU nodes: a pod whose claim is
left unresolvable is then replaced by the [claim recovery job](#gpu-claim-recovery).

Removing a node is by hand: `kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`
(volumes on it are lost with it), `kubectl delete node <node>`, then the
[reset](#resetting-a-failed-run) on that host, and remove it from the file. On every remaining
node, delete the rules naming its address (`sudo ufw status numbered`, then `sudo ufw delete
<number>` for each `yakir nodes` and `yakir pods to nodes` rule with it, from the highest number
down): a machine given that address later would otherwise inherit them.

### Caveats

- **The disk or striped array behind a node's `local_path_dir` is every volume of that node**:
  losing it loses those PVs. Velero, when configured, is the backup.
- **The node stays down while that filesystem is missing**: the kubelet and cri-o require it
  (`RequiresMountsFor`) and stop when it is unmounted (`BindsTo`), so a boot or an unmount
  without it leaves the cluster stopped rather than creating volumes on the root filesystem.
  With `nofail` on its fstab line, the host's other services and SSH still come up. Once it is
  mounted again, `sudo systemctl start crio kubelet` brings the node back (a failed dependency
  is not retried). Stopping or restarting the mount unit takes the node down with it. It must
  be mounted from `/etc/fstab` (or a `.mount` unit): the run refuses a mount systemd has no
  unit for.
- **No high availability**: upgrades and host reboots take the whole cluster down.
- **The nodes' network must be trusted**: with several nodes, the tunnels (8472/udp, and
  6081/udp with `--cloud-in-k8s`) are admitted by source address, which another machine on the
  same network can forge, and carry pod traffic unencrypted.
- **Several nodes need Cilium or Flannel**: `-c calico` is refused, its BGP and IP-in-IP traffic
  is not opened between nodes.
- **Port 80 serves only ACME challenges**: HAProxy passes a `GET` or `HEAD` on
  `/.well-known/acme-challenge/<token>` (one base64url token, nothing more) to Traefik
  unchanged, for Let's Encrypt HTTP-01, and answers
  every other request on port 80 with a `301` to the same URL over https. So port 80 can stay
  open to the internet for certificate issuance while 443 is not, and every Ingress needs TLS:
  one served only over HTTP is never reached.
- **One node carries every pod**: the kubelet's limit is raised to 250 (`k8s_max_pods`; its
  default is 110; tag `kubelet-limits`, which also sets the per-pod PID limit), and charts whose pods may not share a node roll out without a surge. The
  inotify instances a user may hold go from the kernel's 128 to 8192
  (`k8s_inotify_max_user_instances`, in `/etc/sysctl.d/60-yakir-inotify.conf`, tag `inotify`):
  every container running as root shares one budget.
- **A node registers its host address, never the ingress address**: the kubelet gets
  `--node-ip` in `/etc/default/kubelet` (tag `kubelet-node-ip`; every node registers its own
  host address the same way), because the ingress address sits on the same interface and can come first at
  boot. A node that registered another address before this setting keeps its host-network pods
  on the old pod IP until they are recreated; for Kube-OVN, delete in this order the pods of
  `ovn-central`, `ovs-ovn`, `kube-ovn-controller`, `kube-ovn-monitor`, `kube-ovn-cni` and
  `kube-ovn-pinger` (`kubectl -n kube-system delete pod -l app=ovn-central`, …), waiting for each
  to be Ready. If Kube-OVN was installed while the node had the wrong address, its chart baked
  that address into the controller's database address: run
  `helm -n kube-system upgrade kube-ovn <chart> --version <installed version> --reuse-values` first. The kubelet then files a serving certificate request for the new address:
  the [CSR approver](#control-plane-hardening) approves it when that address is an inventory node
  address, and denies a request for any other address.
- Container images live on the root filesystem (`/var/lib/containers`); the kubelet's
  `nodefs`/`imagefs` eviction thresholds protect the host.
- With `--cloud-in-k8s`, Kube-OVN loads Open vSwitch and adds `ovn0` and iptables rules on the
  host itself. Removing it follows [Reverting](#reverting), then a reboot.

### Control-plane hardening

A fresh install passes these CIS Kubernetes Benchmark checks, which the `bench` role reports on
every run (it prints the failed checks and the totals; the full report is saved in
`/tmp/kube-bench-output-<host>.txt` on the first manager):

- **etcd runs as a system user `etcd`** on every manager. The account has no login shell. An
  existing account of that name is reused untouched, but only if it is a system account without a
  login shell; otherwise the run stops.
  - **Data directory:** `/var/lib/etcd` is owned by `etcd`, mode 0700.
  - **Static pod:** kubeadm runs it with that UID and GID through a patch,
    `/etc/kubernetes/patches/etcd+strategic.yaml`.
  - **Certificates:** kubeadm's PKI directory stays `root:root`, so etcd serves with its own copies
    of its serving and peer certificates and keys. They live in `/etc/kubernetes/etcd-tls`
    (`etcd:etcd`, 0600; the directory is root's, open to the `etcd` group).
    - They are made before etcd first starts, at init or before a manager joins.
    - `yakir-etcd-tls-sync.path` copies them again whenever kubeadm rewrites the originals, for
      example on `kubeadm certs renew` or `kubeadm upgrade`, and `yakir-etcd-tls-sync.timer`
      checks them hourly in case systemd missed a change. etcd picks up a renewed certificate on
      its next connection, without a restart.
    - A replay copies them too (the `controlplane` tag, or a full run). The `etcd-user` tag only
      covers the account, the data directory, the patch and the units.
  - **Upgrades:** on a cluster created with this setup, always give `kubeadm upgrade apply` and
    `kubeadm upgrade node` the option `--patches /etc/kubernetes/patches`. Without it, etcd's new
    manifest keeps the flags that point at `/etc/kubernetes/etcd-tls` but loses the mount, so etcd
    does not start and the upgrade rolls back. Never pass it on a cluster created before this
    setup: etcd's data there is still root's, and the patched etcd would crash-loop.
  - **etcdctl:** run it on the host as root, not through `kubectl exec`. The etcd container's user
    cannot read `healthcheck-client.key`, for example:
    `sudo ETCDCTL_API=3 etcdctl --endpoints https://127.0.0.1:2379 --cacert /etc/kubernetes/pki/etcd/ca.crt --cert /etc/kubernetes/pki/etcd/healthcheck-client.crt --key /etc/kubernetes/pki/etcd/healthcheck-client.key endpoint health`
- **Profiling is off** on the API server, the controller manager and the scheduler
  (`--profiling=false`).
- **The API server verifies the kubelets' serving certificates** against the cluster CA
  (`--kubelet-certificate-authority`). Kubelets request those certificates from the cluster CA
  (`serverTLSBootstrap`), and [kubelet-csr-approver](https://github.com/postfinance/kubelet-csr-approver),
  in `kube-csr-approver` (role `csr_approver`, tag `csr-approver`), approves a request, at
  install and at every renewal, only when it comes from the node it names, that name is one of
  the inventory's nodes, and each of its addresses is one of the inventory's node addresses; it
  denies the others. An admission policy, `kubelet-serving-requesters`, refuses such a request
  from any identity but an inventory node's, so a bootstrap token cannot mint a node name to get
  one. The approver still cannot tell which address is whose: a node whose root is compromised
  could get a certificate for another node's address (and for a name starting with its own). It
  runs on the managers only, where a compromised worker cannot read its token, and its image is
  pinned by digest. `/etc/kubernetes/kubeadm.conf`, which holds the bootstrap token, is root's,
  mode 0600. The run then waits until the API server reaches every node's kubelet through the node
  proxy, the path of `kubectl logs` and `exec`, and fails naming a node it cannot reach. A node
  added later is approved once the role runs again with the new inventory.
- **The kubelet's files are readable by root only**: `/var/lib/kubelet/config.yaml` is 0600, and
  the kubelet unit and kubeadm's drop-in (`/lib/systemd/system/kubelet.service`,
  `/lib/systemd/system/kubelet.service.d/10-kubeadm.conf`) carry a `dpkg-statoverride` to
  `root root 0600`, which dpkg reapplies on every package upgrade (tag `kubelet-files`). Remove
  one with `sudo dpkg-statoverride --remove <path>` (the mode stays until the next upgrade).

The control-plane flags and etcd's user take effect when the cluster is created: a cluster
installed before them keeps its static pod manifests. A replay still creates the `etcd` user, the
patch, the data directory's owner, the certificate copies and their path unit, installs the
approver and sets the file modes.

### Resetting a failed run

A failed run is reset with `kubeadm reset`, then removing `/etc/netplan/60-yakir-ingress.yaml`
(`netplan generate`, then `ip addr del` of the ingress address), the two `50-yakir-cpu.conf`
slice drop-ins, the `50-yakir-local-path.conf` drop-ins of `kubelet.service` and `crio.service`, `/etc/ssh/sshd_config.d/10-yakir.conf`, `/etc/modules-load.d/br_netfilter.conf`, the `60-yakir-*.conf` files in `/etc/sysctl.d/`, the `yakir` ufw rules
(`ufw status numbered`) and the `YAKIR` PAM blocks, before running again.

On a manager, `kubeadm reset` leaves etcd's copies of the destroyed cluster's private keys in
`/etc/kubernetes/etcd-tls`. Remove them, along with the rest of the control-plane hardening,
when the host is not redeployed:

```sh
sudo systemctl disable --now yakir-etcd-tls-sync.path yakir-etcd-tls-sync.timer
sudo rm -rf /etc/kubernetes/etcd-tls /etc/kubernetes/patches
sudo rm -f /etc/systemd/system/yakir-etcd-tls-sync.{service,path,timer} \
  /usr/local/libexec/yakir-etcd-tls-sync
sudo systemctl daemon-reload
sudo userdel etcd   # only if yakir created it
sudo dpkg-statoverride --remove /lib/systemd/system/kubelet.service
sudo dpkg-statoverride --remove /lib/systemd/system/kubelet.service.d/10-kubeadm.conf
```

## Backup

Prerequisites
- have a S3 instance reachable (MinIO or AWS S3)
- generate access key credentials (ID and Secret) with the S3 instance
- create a bucket named "velero"
- provide server URL, credentials, and region (for MinIO, you can create a "minio" region) to `deploy-to-baremetal`

Add parameters to enable a daily backup with Velero, for example
```bash
./deploy-to-baremetal -c cilium \
  --kube-domain k8s.local \
  --backup-server https://minio.local \
  --backup-access-key xxxxxxxxxxxxx \
  --backup-access-secret xxxxxxxxxxxxxxxxxxxxx \
  --backup-region minio
```

## Reloader

A ConfigMap or Secret change does not restart the workloads reading it: a mounted
volume is refreshed eventually, but a value consumed through `env` or `envFrom`
keeps whatever the container read at startup. The reloader role deploys
[stakater/reloader](https://github.com/stakater/reloader) in the `kube-reloader`
namespace, which watches every namespace and rolls the workloads that opt in.

Opt a Deployment, StatefulSet or DaemonSet in with an annotation on the workload
itself (not on its pod template)

```yaml
metadata:
  annotations:
    # roll on a change of any configmap or secret the workload references
    reloader.stakater.com/auto: "true"
    # or scope it to named resources instead
    configmap.reloader.stakater.com/reload: "my-configmap,my-other-configmap"
    secret.reloader.stakater.com/reload: "my-secret"
```

Nothing is reloaded without one of those annotations. To reload every workload of
the cluster instead, including the platform stack, run with
`-e reloader_auto_reload_all=true`; a workload then opts out with
`reloader.stakater.com/auto: "false"`.

The annotation gates what is *restarted*, not what is *read*: watching the whole
cluster means the chart binds a ClusterRole granting the reloader service account
`get`/`list`/`watch` on every ConfigMap and Secret of the cluster, the velero
and Argo CD credentials included. That is the cost of a cluster-wide
watcher - to narrow it, set `reloader.watchGlobally: false` and list the
namespaces to watch in `reloader.namespaces`, which makes the chart create a
namespace scoped Role in each one instead of the ClusterRole.

Argo CD managed workloads are worth a thought: the default reload strategy stamps
an annotation on the pod template, which Argo CD then sees as drift and self-heals
away, so an opted-in workload rolls twice. Set `reloader.reloadStrategy: env-vars`
for those if the double rollout matters.

## Reflector

A `secretKeyRef` only resolves inside its own namespace, so a value several
namespaces need has to exist several times - the gitops role still writes the
LiteLLM master key into two namespaces by hand for exactly that reason, and
migrating it is a later change. The reflector role deploys
[emberstack/kubernetes-reflector](https://github.com/emberstack/kubernetes-reflector)
in the `kube-reflector` namespace, which mirrors an annotated resource into the
namespaces that need it and keeps the copies in step with the source.

Nothing is copied anywhere until the **source** opts in. Annotate the source
secret or configmap, and let reflector create the mirrors

```yaml
metadata:
  annotations:
    reflector.v1.k8s.emberstack.com/reflection-allowed: "true"
    # which namespaces may hold a mirror. Comma separated regexes, each matched
    # against the whole namespace name, so these two entries are exact - while
    # "ai-.*" would also cover every other ai- namespace.
    reflector.v1.k8s.emberstack.com/reflection-allowed-namespaces: "ai-llm,ai-mcp"
    # create the mirrors automatically rather than declaring each one, in these
    # namespaces - which are checked against the allowed list above as well
    reflector.v1.k8s.emberstack.com/reflection-auto-enabled: "true"
    reflector.v1.k8s.emberstack.com/reflection-auto-namespaces: "ai-llm,ai-mcp"
```

Treat both namespace lists as mandatory and keep them narrow. An empty or absent
list means *every* namespace, so an auto-enabled source without them is mirrored
cluster-wide, `kube-system` included. `reflection-allowed-namespaces` is the one
that matters most: it alone gates the manual `reflects` path below, so a secret
whose allowed list is open can be pulled into any namespace by anyone able to
create an empty secret there.

Or declare the mirror yourself, naming its source as `<namespace>/<name>`

```yaml
metadata:
  annotations:
    reflector.v1.k8s.emberstack.com/reflects: "kube-cert/wildcard-tls"
```

A mirror written by something other than reflector - an ansible task, a helm
chart - needs `reflector.v1.k8s.emberstack.com/reflected-version: ""` alongside
it. Reflector stamps the source's version on a mirror it has synced and skips a
mirror that already carries the current one, so re-applying a manifest over a
synced mirror otherwise leaves the re-applied content in place for good.

Two behaviours worth knowing before relying on it: deleting the source deletes
every automatic mirror, as does narrowing the allowed namespaces afterwards.

The third is a trap, and upstream documents the opposite. A pre-existing
resource of the same name is only skipped when reflector reacts to a change of
the *source*. On a namespace event - including the replay of every namespace
each time the watch session restarts, hourly by default - it instead creates,
takes the 409, re-reads the existing object and patches its data, with no check
that the object is a mirror of anything (`ResourceMirror.ResourceReflect`, and
`SecretMirror` replaces `data` wholesale). So an annotated source silently
overwrites any same-named secret or configmap in every namespace its annotations
permit. Name your target namespaces, and never give a source a name that
collides with something you do not own.

Mirroring means writing, so this controller's ClusterRole covers every configmap
and secret of the cluster with every verb - broader than the reloader's read-only
watch, and not something the chart lets you trim.

`reflector_excluded_namespaces` narrows that, but not in the direction the name
suggests: it filters the watch by the namespace a resource *lives in*, so an
excluded namespace can never be a reflection **source**. Nothing stops it being
a **target** - namespaces are cluster scoped, their events are never filtered,
and upstream pins that behaviour in a test. The default of `kube-system`
therefore means no secret sitting in `kube-system` can be fanned out across the
cluster, and equally that `kube-root-ca.crt` and its neighbours cannot be used
as a mirror source. Keeping mirrors *out* of a namespace is the source
annotations' job, above. Unlike those annotations, this value is a glob and not
a regex - `kube-*` works, `kube-.*` silently matches nothing. Set it to `""` for
the chart's own default of excluding nothing.

## Tracing

The tracing role completes the observability stack with traces, in the `kube-tracing` namespace:

- **OpenTelemetry Collector**, the one OTLP endpoint of the cluster, for every
  signal: `otel-collector.kube-tracing.svc.cluster.local:4317` (gRPC) and `:4318`
  (HTTP). It tags what it receives with the sending pod's namespace, name, node and
  workload, then routes traces to Tempo, metrics to Prometheus and logs to Loki.
  It is not published on the ingress.
- **Tempo** stores the traces for 7 days, like Loki keeps logs, and turns them into
  `traces_spanmetrics_*` and `traces_service_graph_*` series in Prometheus.
- **OpenTelemetry Operator**, for auto-instrumentation. Yakir installs the operator
  only: a namespace that wants it declares an `Instrumentation`, and its pods opt in
  with an annotation

```yaml
apiVersion: opentelemetry.io/v1alpha1
kind: Instrumentation
metadata:
  name: default
  namespace: ai-llm
spec:
  exporter:
    endpoint: http://otel-collector.kube-tracing.svc.cluster.local:4318
  propagators: [tracecontext, baggage]
---
# on the pod template of a Deployment in ai-llm
metadata:
  annotations:
    instrumentation.opentelemetry.io/inject-python: "true"
```

The platform traces itself too: Traefik opens a span for every request it routes
and passes the W3C `traceparent` header to the backend, and Argo CD, Grafana, Loki
and Tempo send their own spans. A request through the ingress is therefore one
trace from the edge to the application.

In Grafana the three datasources link to one another:

- a span links to its pod's logs in Loki, filtered on the trace id, and to request
  rate, error rate and p95 latency in Prometheus; the Tempo datasource also draws a
  service graph;
- a log line carrying a trace id (`trace_id`, `traceId`, `traceID` in the line, or
  the `trace_id` field the OTLP pipeline stores) links to the trace in Tempo;
- an exemplar on a Prometheus panel links to the trace that produced it.

The span-to-logs link filters on the `namespace_name` and `pod_name` labels Fluent
Bit sets, so it finds what a pod writes to stdout. Logs sent over OTLP carry
`k8s_namespace_name` and `k8s_pod_name` instead; reach them from the trace id link
on the log side, or query them in Explore.

Prometheus accepts pushed metrics (OTLP from the collector,
remote-write from Tempo) and stores exemplars. Neither receiver authenticates, so
both are open to the pods of the cluster only: `/api/v1/write` and `/api/v1/otlp`
answer 403 on the public `exporter.<domain>` host.

The collector does not authenticate its senders: every pod of the cluster can send it
traces, metrics and logs, the latter reaching Loki under the collector's own gateway
credentials. What it does guarantee is provenance - the `k8s.*` attributes on a signal are
always looked up by the collector from the sending pod's address, never taken from the
sender - so a namespace filter added later can be trusted. Restrict who reaches
`otel-collector` with a NetworkPolicy before running untrusted workloads.

Tracing is always deployed, together with monitoring and log collection.

## Audit and runtime security

Three sources record what happens on a cluster, all always deployed and all shipped
to Loki.

### Host audit (auditd)

The `host_audit` role installs auditd on every host and adds yakir's rules as one
file of its own, `/etc/audit/rules.d/50-yakir.rules`. The host's other rules files
are left alone, and the rules are never made immutable (`-e 2`): the owner can still
change them without a reboot.

| Key | What is recorded |
|-----|------------------|
| `identity` | writes to `passwd`, `group`, `shadow`, `gshadow`, `opasswd` |
| `sudoers` | `/etc/sudoers` and `/etc/sudoers.d` |
| `sshd` | `sshd_config` and `sshd_config.d` |
| `kube-config` | everything below `/etc/kubernetes` (configuration, PKI, static manifests) |
| `kubelet` | the kubelet's `config.yaml`, its PKI and `/etc/default/kubelet` |
| `cron` | `/etc/crontab`, the `cron.*` directories, `/var/spool/cron` |
| `systemd` | `/etc/systemd/system` and `/usr/lib/systemd/system` |
| `audit-config` | `/etc/audit` itself |
| `privileged-exec` | every program run as root by a human login session (login uid 1000 or above) |
| `privileged-tool` | every run of `sudo`, `su`, `passwd`, `chsh`, `newgrp`, `mount`, `umount`, `crontab` by such a session |

Processes with no login uid (containers, system services, the kubelet mounting
volumes) are not recorded by the two command rules. A deploy itself runs as the
operator's login, so each run leaves its root commands in the log.

```sh
sudo ausearch -k sudoers -i          # who changed sudoers, and with what
sudo ausearch -k privileged-exec -i --start today
sudo aureport -x --summary           # programs run, by count
```

auditd rotates its own log: `/var/log/audit/audit.log`, 100 MB per file, 10 files
(`host_audit_max_log_file`, `host_audit_num_logs`). A low or full disk is reported to
syslog or suspends logging; it never halts the host. Only one daemon can own the
kernel's audit socket: if another audit consumer already holds it, the run stops and
names it.

Live hosts take it with `./deploy-to-baremetal <your usual flags> --ansible-tags auditd`. To revert on a host:
`sudo rm /etc/audit/rules.d/50-yakir.rules && sudo augenrules --load`, then
`sudo apt purge auditd` if nothing else needs it.

### API server audit

Every kube-apiserver writes an audit log to `/var/log/kubernetes/audit/audit.log` on
its manager (JSON, 30 days, 10 backups of 100 MB: kube-bench's CIS audit-log checks).
The policy, `/etc/kubernetes/audit/policy.yaml`, records:

| Level | Requests |
|-------|----------|
| None | health, readiness, version, metrics and OpenAPI endpoints; reads (`get`, `list`, `watch`) by the scheduler, the controller manager, the API server, kube-proxy and the nodes; leases; events |
| Metadata | Secrets, ConfigMaps, service-account tokens and TokenReviews: who, what, when, never the body |
| RequestResponse | creates, updates, patches and deletes of RBAC objects, in full |
| Metadata | everything else, exec, attach and port-forward included (the command is in the request URI) |

Secrets stay at Metadata on purpose: a body would put their values in the log, in
Loki and in Falco.

Each kube-apiserver also sends its events to Falco's k8saudit source on its own
manager's loopback (`/etc/kubernetes/audit/webhook.yaml`), in batch mode: when Falco
is away, events are dropped from that feed and requests never wait. The log file
still receives everything.

A new cluster has these settings in `kubeadm.conf` from the start. A running one takes
them with `./deploy-to-baremetal <your usual flags> --ansible-tags apiserver-audit`, one
manager at a time:

- kubeadm's stored ClusterConfiguration (`kubeadm-config` in `kube-system`) gets the
  flags and mounts, so a later `kubeadm upgrade` keeps them;
- the manager's manifest is backed up to `/etc/kubernetes/kube-apiserver.yaml.bak-yakir`
  and rendered again by `kubeadm init phase control-plane apiserver`;
- its kube-apiserver restarts once, and the run waits for `/readyz` before the next
  manager. On a single-node cluster the API is away for 30 to 60 seconds.

A later change to the policy or the webhook file restarts each kube-apiserver once, the
same way: it is stopped with 30 seconds to drain, and the previous policy is kept beside
the new one as `policy.yaml.<n>.<date>~`. Once a kube-apiserver is ready, the checksum of
the files it loaded goes to `/etc/kubernetes/audit/loaded.sha256`; a replay restarts it
only when the files differ from that, so a run that failed half-way still restarts it
next time, and a replay with nothing to change restarts nothing. If it does not come back,
the run stops and says which backup to restore.

```sh
sudo tail -n1 /var/log/kubernetes/audit/audit.log | jq '{user: .user.username, verb, uri: .requestURI}'
```

To revert on a manager upgraded by this version: copy
`/etc/kubernetes/kube-apiserver.yaml.bak-yakir` over
`/etc/kubernetes/manifests/kube-apiserver.yaml` (on a cluster built with it, there is no
such backup: remove the `--audit-*` flags and the two audit mounts from that manifest),
remove the `audit-*` entries from
`apiServer.extraArgs` and `extraVolumes` in `kubeadm-config`, then delete
`/etc/kubernetes/audit`. A replay with this version puts them back.

### Runtime security (Falco)

Falco 0.45 watches what containers and API clients do, from two workloads in
`kube-falco` (Pod Security `privileged`):

- the **`falco`** Helm release, a DaemonSet on every node: the `modern_ebpf` driver with
  capabilities (`BPF`, `PERFMON`, `SYS_RESOURCE`, `SYS_PTRACE`) instead of a privileged
  container, the image's stock rules plus yakir's, and Falcosidekick;
- the **`falco-k8saudit`** DaemonSet on each control-plane node: no driver, host
  networking, the `k8saudit` and `json` plugins listening on `127.0.0.1:9765` for that
  manager's kube-apiserver, as an unprivileged user with a read-only root.

| Rule | Priority | Fires when |
|------|----------|------------|
| Terminal shell in container | Warning | a shell starts on a terminal in a container (stock rule, raised from Notice) |
| Yakir outbound connection | Notice | a container connects to an address outside `falco_private_cidrs` (off with `falco_outbound_log_enabled: false`) |
| Yakir outbound connection from a no-egress namespace | Warning | the same, from a namespace in `falco_no_egress_namespaces` |
| Yakir connection to a node address | Warning | a container connects to a node's address or the ingress address (`falco_node_addresses`, from the inventory) or to `169.254.0.0/16`, outside `falco_trusted_namespaces` |
| Yakir write below etc in a container | Warning | a container opens a file below `/etc` for writing |
| Yakir write below a binary directory in a container | Warning | the same below `/bin`, `/sbin`, `/usr/bin`, `/usr/sbin`, `/usr/local/bin`, `/usr/local/sbin` |
| Yakir file moved or linked below etc or a binary directory in a container | Warning | a container renames or links a file into one of those directories |
| Yakir exec or attach into a pod | Warning | `kubectl exec` or `attach`, naming the user, the pod and the command |
| Yakir port-forward to a pod | Notice | `kubectl port-forward` |
| Yakir exec through the node proxy | Warning | exec, attach or run through `nodes/proxy`, straight to the kubelet |
| Yakir refused exec, attach or port-forward | Notice | the API server refused one of them (403 and the like) |

yakir's rules watch the cluster's pods only: a container the host runs by itself (a
Docker service of a shared host) has no namespace, so it raises none of them. The other
stock rules run at their own priorities, Notice and above, for every container. Images in
`falco_write_exception_images` raise no write alert, and users in
`falco_exec_exception_users` no exec, attach, node-proxy or port-forward event. All of these are
defaults of the `falco` role, to override in `group_vars/leader/falco`.

Every event goes to Falco's stdout as JSON, and Fluent Bit ships it to Loki. Warning and
above also go through Falcosidekick to Alertmanager (`severity="warning"` for Warning and
Error, `"critical"` above, expiring after `falco_sidekick_expire_after` seconds), whose
existing routes deliver them to NextSRE and ntfy. Notice events never page anyone.

```logql
{job="fluentbit", namespace_name="kube-falco", container_name="falco"} | json | line_format "{{.message}}" | json | priority="Warning"
{job="fluentbit", namespace_name="kube-falco", container_name="falco"} |= "Yakir outbound connection"
```

Nothing is fetched at runtime: falcoctl is off, the chart archive (`falco_chart_sha256`)
and the plugin tarballs (`falco_plugins`) are checked against pinned sha256s, and the
Falco and Falcosidekick images are pinned by digest, all in `roles/falco/vars/main.yml`.
To bump, change `global_falco_version` and all the pins in that file together; the
plugins' versions must be ones that Falco release accepts. The chart's Falcosidekick
connection test (`helm test`) uses an unpinned image: it is never run by the deploy.

A live cluster takes it with `./deploy-to-baremetal <your usual flags> --ansible-tags
apiserver-audit,falco`. To revert: `helm -n kube-falco uninstall falco`,
`kubectl delete namespace kube-falco` (the k8saudit DaemonSet goes with it), then on each
manager `sudo rm -rf /usr/share/yakir/falco-plugins`.

### Shipping to Loki

Fluent Bit also runs on the control-plane nodes and tails the two audit logs:

| `job` label | File | Content |
|-------------|------|---------|
| `kube-audit` | `/var/log/kubernetes/audit/audit.log` | one API audit event per line, as JSON |
| `auditd` | `/var/log/audit/audit.log` | the raw auditd records, except `EXECVE`, `PROCTITLE`, `USER_CMD`, `TTY` and `USER_TTY`: a command's arguments (a secret passed as a flag) stay in the host's log |

Both carry a `node` label; users, verbs and keys are fields to filter on, not labels.

```logql
{job="kube-audit"} | json | objectRef_resource="secrets" | verb=~"create|update|patch|delete"
{job="kube-audit"} | json | objectRef_subresource="exec" | line_format "{{.user_username}} {{.requestURI}}"
{job="auditd", node="<node>"} |= `key="sudoers"`
{job="auditd"} |= `key="privileged-exec"` |~ `auid=1[0-9]{3}`
```

The `logcollect` tag must run after `auditd` and `apiserver-audit`, as a full run does:
on a live cluster, add `logcollect` to the same `--ansible-tags` list, after them.

## GitOps and the AI factory

The cluster stops at "base kubernetes". Everything above it — the AI software factory —
lives in a separate `ai-factory` repository that Argo CD reconciles, so factory changes
ship with a `git push` instead of another playbook run against a live cluster.

The `gitops` role is the seam. It is **skipped entirely** unless `--gitops-repo` is set, so
a plain `./deploy-to-baremetal` behaves exactly as before. When it is set the role:

- deploys Argo CD (ingress on `gitops.K8S_DOMAIN`) and the CloudNativePG operator,
- stores the credentials the Argo CD applications cannot generate for themselves,
- registers a root application pointing at the `apps/` folder of the ai-factory repository.

```bash
./deploy-to-baremetal -c cilium \
  --kube-domain k8s.mydomain.io \
  --gitops-repo git@github.com:ricofehr/ai-factory.git \
  --gitops-ssh-key ~/.ssh/ai_factory_deploy \
  --llama-api-key xxxxxxxxxxxx \
  --backup-server https://minio.mydomain.io --backup-access-key xxxx --backup-access-secret xxxx
```

Bootstrap secrets are created from these parameters rather than committed to the GitOps
repository, which keeps `ai-factory` free of credentials. A few are generated in-cluster on
the first run and reused afterwards, because a new value on a replay would break what
already uses them: the LiteLLM master key, Keycloak's bootstrap administrator, the context
graph password, and the two
credentials of the cloud console below.

- `cloud-portal-oidc`, key `client-secret`: the OIDC client secret the
  [cloud-in-k8s](#cloud-in-k8s-prerequisites) console signs people in with. One value, in
  `ai-identity`, where the GitOps repository's realm configuration reads it, and, with
  `--cloud-in-k8s`, in `gcloud-console`, where the console mounts it. Turning the flag on
  later publishes the value already stored, not a new one.
- `cloud-realm-admin`, keys `username` and `password`, in `ai-identity`: the first
  administrator of the cloud realm (`gitops_cloud_realm_admin_user`, `cloud-admin`). The
  password is an initial one: the realm configuration applies it only when it creates the
  account, and the first sign-in replaces it. After that the Secret no longer opens anything.
  Deleting it makes the next run generate a new one, which the realm ignores for an account
  that already exists. The user name is read once too: changing the variable after
  the first run has no effect.

Both are written in `ai-identity` whether or not `--cloud-in-k8s` is given, since the realm
configuration runs wherever Keycloak does; without the console nothing else reads them. On a
rebuilt cluster with a restored Keycloak database, both Secrets are generated anew: the realm
configuration writes the new client secret into the realm on its next run, while the
administrator's password stays whatever it was before the rebuild.

### What the root project is allowed to do

Anything committed under `apps/` is applied with the application controller's rights, so the
role scopes the `AppProject` rather than leaving it at Argo CD's permit-everything default:
a list of destination namespaces, a whitelist of cluster-scoped kinds (Namespaces only by the
names of those destinations), and a blacklist of
namespaced ones (`ResourceQuota`, `LimitRange`, `Secret`, `DaemonSet`). `Secret` is denied
because the factory never renders one: its passwords come from CloudNativePG's generated
secrets and the rest are created here. That makes "no credentials in that repository" a
rule the cluster enforces rather than one reviewers have to remember.

The destinations are the factory's own namespaces, plus `kube-gitops` and the ToolHive
operator's. The cluster-scoped whitelist adds `ValidatingAdmissionPolicy` and its binding to
the operator kinds, for the cloud-in-k8s platform's admission policy. Weigh any addition,
since each one widens what a commit can do.

With `--cloud-in-k8s`, one more destination is admitted: `cloud-in-k8s`, the namespace of
that platform, which the role creates at Pod Security `baseline`. The project also gains a
second source, `https://github.com/ricofehr/cloud-in-k8s.git`, so that an Application can
take the chart from the platform's own repository, at a revision ai-factory pins. Weigh it
like a destination: whoever can write to that repository can have Argo CD apply what its
chart renders, within the project's limits. No cluster-scoped kind had to be added for it:
its chart creates CustomResourceDefinitions, ClusterRoles, a ClusterRoleBinding and an
admission policy with its binding, all on the whitelist already, and renders neither a
`Secret` nor a `DaemonSet`. The `cloud-<project>` namespaces its controller creates at
runtime are not destinations: they belong to the platform, outside Argo CD.

The same flag admits a second destination, `gcloud-console`, the namespace of the platform's
web console, which the role creates at Pod Security `restricted`: the console's pod meets it,
and so does the HTTP-01 solver pod cert-manager starts there while a certificate is issued.
It is a destination only: unlike `cloud-in-k8s`, the Namespace object is not the project's to
manage, so nothing committed to one of its sources can weaken that Pod Security level or prune
the namespace, and the console's Application must not ask Argo CD to create it.
Its name deliberately does not start with `cloud-`, the prefix of the namespaces the
platform's controller creates and deletes. The git source above stays in the project until
the GitOps repository no longer takes the platform's chart from it. Apply this (`gitops` tag)
before the GitOps repository starts deploying the console: the other way round, the console's
Application is refused by the project and its pod waits for a Secret that does not exist.

The role also creates `ai-claw`, the namespace of the claw (its hub and the agent pods the
hub starts), at Pod Security `restricted`, whenever GitOps is on. Like `gcloud-console`, it is a
destination only: the Namespace object stays the role's.

The namespaces the role creates for the factory (`gitops_app_namespaces`) enforce `baseline`.

Pod Security baseline admits any Localhost AppArmor profile, by name, and Ubuntu ships
unconfined profiles granting user namespaces (rootlesskit, podman, ...): the
`localhost-apparmor-profiles` admission policy refuses a Localhost profile to every pod outside
`kube-system`, where creating a pod already amounts to cluster admin.

Every container that asks for the runtime's default profile gets `yakir-container`, which the
`crio` role loads and sets as cri-o's default, on every deployment path. Its rules are those of
cri-o's built-in `crio-default`, plus the same signal and ptrace rules for the profile stacked
on `unconfined`: recent Ubuntu kernels apply a container's profile that way
(`kernel.apparmor_restrict_unprivileged_unconfined`, and `no_new_privs`), and with
`crio-default` the processes of one container could then no longer signal one another
(PostgreSQL 18 hangs at initdb). Containers already running keep their profile until they are
recreated. `--ansible-tags apparmor` applies it to a live cluster and restarts cri-o.

### GitHub Actions runners

The ai-factory repository deploys self-hosted GitHub Actions runners with ARC: one scale set
per repository, ephemeral runner pods, and job pods for a job's `container:`, `services:` and
`docker://` steps. What it cannot render itself comes from this role. It is off unless the four
flags are given together, with `--gitops-repo`:

| Flag | Variable |
|------|----------|
| `--github-runners-app-id` | `gitops_github_runners_app_id` |
| `--github-runners-app-installation-id` | `gitops_github_runners_app_installation_id` |
| `--github-runners-app-key-file` | `gitops_github_runners_app_key_file`, a path on the controller |
| `--github-runners-repos a,b` | `gitops_github_runners_repos`, the repositories with a scale set (empty by default) |

The deploy scripts refuse some of them without the others, an unreadable key file, and a
repository name that cannot be part of a namespace name, before anything is built; the role
refuses the same partial set. The key file's path is made absolute. Neither ID is secret; the
key is read on the controller and never passes through a command line. **The flags are permanent**, like
`--cloud-in-k8s`: a later `gitops` run without them drops the namespaces below from the project,
and Argo CD then refuses the runner Applications (nothing is deleted). Keep them in the wrapper
you deploy with.

With them, the role creates:

- **Namespaces**, all at Pod Security `baseline`: `arc-system` (the ARC controller and its
  listeners), `ai-gh-runners` (the scale sets and runner pods, where no workflow holds any
  right), and `ai-gh-jobs-<repository>` for each name given to `--github-runners-repos`, the
  only namespace that repository's runner may act in. They are destinations of the root
  project but not whitelisted Namespace names, like `gcloud-console`, so the project cannot
  relabel them. That is not a boundary against the ai-factory repository itself, whose project
  already admits ClusterRoleBindings and admission policies: these guards are against workflow
  code.
  - **Adding a repository**: add it to `--github-runners-repos` and run `gitops`, then add its
    scale set in the ai-factory repository.
  - **Removing one**: remove its scale set in the ai-factory repository first and let Argo CD
    prune it (its Role and RoleBinding go with it), then drop it from the flag and run
    `gitops`, then delete its `ai-gh-jobs-<repository>` namespace. The policies below match
    every namespace starting with `ai-gh-jobs-`, listed or not, so a namespace left behind
    stays guarded.
- **The Secret `github-runners-app`** in `ai-gh-runners` only, type Opaque, keys
  `github_app_id`, `github_app_installation_id` and `github_app_private_key`: the credential
  every scale set names. The App needs repository *Administration: read and write* and
  *Metadata: read*, which is why it lives where no workflow has any right.
- **`github-jobs-pods`**, an admission policy on every pod created in a namespace starting with
  `ai-gh-jobs-`, whoever creates it, a controller included. A pod is refused unless:
  - `hostUsers` is `false`;
  - it runs as `github-runner-job` with `automountServiceAccountToken: false`;
  - its volumes are only `emptyDir`, `configMap`, `secret`, `downwardAPI` or `projected`, and
    projected sources only `configMap`, `secret` or `downwardAPI` (no service account token);
  - it requests only `cpu`, `memory` and `ephemeral-storage` (no device plugin resource such
    as KubeVirt's `kvm`, which needs no host path and so passes Pod Security, no hugepages, no
    resource claim);
  - neither the pod nor any container uses a `Localhost` seccomp profile, which Pod Security
    baseline admits;
  - its resolved priority is not positive (`system-*` classes are refused);
  - `activeDeadlineSeconds` is set, at most `gitops_github_jobs_max_deadline_seconds` (21600).

  The runner hook's job pods meet all of these.
- **`github-jobs-secrets`**, a second policy on the same `ai-gh-jobs-*` namespaces, refusing Secrets of type
  `kubernetes.io/service-account-token`: no workflow can mint a long-lived token there.
- **In each job namespace**, a LimitRange `github-jobs-limits` (`gitops_github_jobs_limits`:
  container defaults of 100m CPU, 128Mi memory and 256Mi ephemeral storage requested, 1Gi
  memory and 2Gi ephemeral storage as limits; at most 2 CPU, 4Gi memory and 10Gi ephemeral
  storage per container; with no default CPU limit, the API server uses the maximum) and a
  ResourceQuota `github-jobs-quota` (`gitops_github_jobs_quota`: 8 pods, 4 CPU and 8Gi memory
  requested, 16Gi of memory limits, 20Gi of ephemeral storage requested and 40Gi as limits,
  32 Secrets, no PVC). The Secret cap keeps a workflow from filling etcd, which stops every
  write in the cluster. The project denies both kinds to the ai-factory repository.
- **A PID limit per pod**: the kubelet's `podPidsLimit` is `k8s_pod_pids_limit` (4096 by
  default, tag `kubelet-limits`), so a fork bomb in a job pod fails at its own limit instead of
  exhausting the host's process table. The kubelet applies it when it creates a pod: pods
  already running when the limit is first set keep none until they are recreated, so restart
  them then (`buildkitd` in `ai-build` first, which runs every build's steps).

Apply it with `--ansible-tags gitops` **before** the ai-factory change deploying the runners is
merged: the other way round, its Applications are refused by the project and the scale sets wait
for a Secret that does not exist. Check the result:

```bash
kubectl get ns -l pod-security.kubernetes.io/enforce=baseline | grep -E 'arc-system|ai-gh-'
kubectl -n ai-gh-runners get secret github-runners-app
kubectl get validatingadmissionpolicy github-jobs-pods github-jobs-secrets \
  -o jsonpath='{range .items[*]}{.metadata.name}: {.status.typeChecking}{"\n"}{end}'
```

**Rotating the key**: replace the file and run `--ansible-tags gitops` again; ARC reads the
Secret when a listener starts, so then restart the listeners
(`kubectl -n arc-system delete pod -l app.kubernetes.io/component=runner-scale-set-listener`).

**Reverting**, in this order:

1. Remove the runner Applications from the ai-factory repository (scale sets first, then the
   controller) while the project still admits them, so ARC clears its finalizers.
2. Run `--ansible-tags gitops` without the four flags: the project drops the namespaces.
3. `kubectl delete validatingadmissionpolicybinding,validatingadmissionpolicy github-jobs-pods github-jobs-secrets`
4. Delete the namespaces `arc-system`, `ai-gh-runners` and `ai-gh-jobs-*`, which takes the
   Secret, the LimitRanges and the quotas with them.

### Factory delivery

ai-factory builds images on a BuildKit daemon in the cluster and delivers the factory's apps
from a deployments repository, one `prod-<app>` namespace each. What it cannot render itself
comes from this role:

| Flag | Variable |
|------|----------|
| `--factory-deployments-repo` | `gitops_apps_repo_url`, the deployments repository as Argo CD reads it |
| `--factory-deployments-ssh-key` | `gitops_apps_repo_ssh_key`, the private half of a **read-only** deploy key, a path on the controller |
| `--factory-registry` | `gitops_factory_registry`, the host name of the registry the builds push to |
| `--factory-registry-ip` | `gitops_factory_registry_ip`, its address (by default the control-plane node's address) |

The two repository flags go together, and so do the two registry flags (the scripts refuse
half a pair), each with `--gitops-repo`. Like the runner flags, keep them in the wrapper: a
later `gitops` run without them leaves the project and the cluster Secret below as they are,
but no longer updates them.

Builds run in a job namespace of their own per build repository,
`ai-gh-jobs-<repository>-build`, where only the build runner acts: list `<repository>-build` in
`--github-runners-repos` and it gets the job namespaces' policies, limits and quota like any other.

Always, with the gitops role:

- **`ai-build`**, at Pod Security `privileged`: BuildKit runs there as root of a pod user
  namespace, with mount capabilities, under the **`buildkitd` AppArmor profile** the `crio` role
  loads on every node (`--ansible-tags apparmor`). The Localhost AppArmor policy admits a
  Localhost profile in `ai-build` and `kube-system` only. `ai-build` is a destination of the
  root project, not a whitelisted Namespace name.
- **The `factory-apps-*` admission policies** on `prod-*` namespaces: such a namespace is held to
  Pod Security baseline or restricted and must carry `factory.nextdeploy.io/app-namespace`;
  an Ingress or a Certificate there may only name `<app>.apps.<domain>` (from
  `letsencrypt-prod` or `letsencrypt-staging`); its quota is capped; no pod starts before the
  quota exists; Services stay ClusterIP; no Traefik or Gateway routes.

With the repository flags:

- **The AppProject `factory-apps`**: the deployments repository as its only source, `prod-*` as
  its only destinations, no cluster-scoped kind but a Namespace of those names, and a whitelist
  of the kinds the app chart renders.
- **The repository Secret `factory-deployments-repo`** in Argo CD's namespace, with the deploy key.

With the registry flags:

- **CoreDNS** resolves the name to the address, from a block between `# BEGIN yakir factory
  registry` and `# END yakir factory registry` in its default server block, rewritten on every
  run (its `reload` plugin applies it without a restart). The nodes must already resolve it,
  as for `--container-registry-mirror`.
- **Argo CD's local cluster Secret** (`in-cluster`) is labelled
  `factory.nextdeploy.io/registry-cluster` and annotated `factory.nextdeploy.io/registry`: the
  delivery ApplicationSet selects it and hands the name to every app's chart, so no repository
  writes it.

Applying it to a running cluster: `deploy-yakir --ansible-tags apparmor,gitops` with the four
flags. Reverting: drop the flags, then delete the CoreDNS block, the `in-cluster` Secret, the
`factory-deployments-repo` Secret, the `factory-apps` AppProject, the `factory-apps-*` policies
and bindings, the `ai-build` namespace, and on every node the `buildkitd` profile
(`apparmor_parser -R /etc/apparmor.d/buildkitd`, then delete the file).

### Applying to a live cluster

`--ansible-tags` runs only the roles and tasks carrying those tags. For instance, after a
change to the factory's prerequisites:

```bash
./deploy-to-baremetal … --ansible-tags gitops,csi,ingress,haproxy,monitoring
```

Argo CD polls the ai-factory repository every 60 seconds, so a merge there lands within
about a minute without a manual refresh.

Once Argo CD is up, get the initial admin password with

```bash
kubectl -n kube-gitops get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' | base64 -d
```

### Removing the GitLab-era leftovers

The gitops role no longer sets up GitLab or its runners, and HAProxy and Traefik no longer
carry Git over SSH. (BuildKit's namespace and profile and the `factory-apps` project and
policies came back later, for GitHub, under [Factory delivery](#factory-delivery): skip their
lines below on a cluster that uses it.) A cluster deployed
before keeps what those versions created. Once ai-factory has removed its GitLab applications,
delete it by hand, once. First replay `haproxy`, `ingress` and `gitops`
(`--ansible-tags haproxy,ingress,gitops`) with the two flags removed from any wrapper (the
scripts refuse `--gitlab-backup-passphrase-file` and `--minio-admin-credentials-file` now):
HAProxy and Traefik drop port 2222, the root project drops the three namespaces from its
destinations, and the Localhost AppArmor policy's match conditions are reset, without its
build-namespace exception. Then:

```bash
kubectl delete namespace ai-gitlab ai-runners ai-build
kubectl -n kube-gitops delete appproject factory-apps
for p in namespaces ingress-hosts certificate-hosts quotas pods services routing quota-required hosts resources; do
  kubectl delete validatingadmissionpolicybinding,validatingadmissionpolicy "factory-apps-$p" --ignore-not-found
done
# on every node
sudo apparmor_parser -R /etc/apparmor.d/buildkitd; sudo rm -f /etc/apparmor.d/buildkitd
# on bare metal, the yakir ufw rules of 2222 on the ingress address
sudo ufw status numbered | grep 'yakir ingress' | grep -w 2222   # then: sudo ufw delete <number>, highest first
```

On the S3 server, with an admin alias (`mc`), delete what the role created there: the
`factory-gitlab-*` buckets, the `gitlab-objects` user and its `gitlab-objects-rw` policy, the
`gitlab-backup` user and its `gitlab-backup-writer` policy, and the object-locked
`gitlab-backups` bucket (its GOVERNANCE lock needs `--bypass`, or let its retention run out).

## cloud-in-k8s prerequisites

[cloud-in-k8s](https://github.com/ricofehr/cloud-in-k8s) serves cloud networks, disks and
instances out of a Kubernetes cluster. Its chart runs anywhere with its backends off; to turn
them on, the cluster must offer a second pod network and a virtual machine runtime.
`--cloud-in-k8s` (`global_cloud_in_k8s_enabled`) installs them. It is off by default, and a
cluster deployed without it is untouched, its CNI configuration included.

| Step | Tag | What it does |
|------|-----|--------------|
| Shared CNI directory | `cni` | Cilium no longer owns `/etc/cni/net.d` alone (`cni.exclusive=false`), so other plugins can write there. Its agents restart once, node by node; nothing else in its configuration changes |
| Kube-OVN | `kubeovn` | Installed in non-primary mode: the cluster's own CNI keeps the pod network, Kube-OVN only serves pods that ask for one of its networks. Also enables its VPC NAT gateways |
| Multus | `multus` | Becomes the first CNI plugin the container runtime calls for every new pod, and hands the pod network to the primary CNI. Optionally creates the external network of the NAT gateways |
| CDI and KubeVirt | `virtualization` | Disk image imports and virtual machines, KubeVirt with the `DeclarativeHotplugVolumes` feature gate |
| Argo CD project | `gitops` | Admits the `cloud-in-k8s` and `gcloud-console` namespaces, see [What the root project is allowed to do](#what-the-root-project-is-allowed-to-do) |

The chart itself is not deployed here: that is the ai-factory repository's job.

What to know before turning it on:

- **The flag is permanent.** Once a cluster has Multus, every later run must carry
  `--cloud-in-k8s` (and, with Cilium, `--reserved-pod-range` or `--no-pod-range-check`), so put it in whatever
  wrapper you deploy with. Without it Cilium would
  take the CNI directory back and rename the Multus and Kube-OVN configurations away, so
  the `cni` role refuses to run that way while Multus is deployed. A run limited to
  `gitops` is not refused: without the flag it drops the `cloud-in-k8s` and `gcloud-console`
  destinations until the next run with it.
- **Tested next to Cilium only**, in VXLAN tunnel mode with kube-proxy. The roles do not
  check the CNI plugin, and Kube-OVN's configuration is named to sort after Calico's and
  Flannel's as well, but neither pairing was tried. Kube-OVN brings its own interface
  (`ovn0`), routes and iptables rules to every node: check the primary CNI after installing it.
- **Kube-OVN reserves two ranges** on every node, `100.65.0.0/16` for its default subnet and
  `100.64.0.0/16` to join the nodes to it. They are moved off the chart's default subnet,
  `10.16.0.0/16`, which lies inside the `10.0.0.0/8` pool of older Cilium clusters. Both
  are RFC 6598 shared address space, which carrier-grade NAT and overlay VPNs (Tailscale and
  the like) also use. If either is a network your nodes must reach, move it with
  `kube_ovn_pods_cidr`, `kube_ovn_pods_gateway` and `kube_ovn_join_cidr` before the first
  install.
- **Pods are addressed from the cluster's pod CIDR**, see
  [where pods get their addresses](#where-pods-get-their-addresses): `10.244.0.0/16` on a
  cluster built now, but still `10.0.0.0/8` on a Cilium cluster built before.
- **Reserve every range the nodes route** in the platform's `compute.reservedRanges`, or a
  project subnet can be created over them: the pods' range, the service CIDR
  (`10.96.0.0/12`), Kube-OVN's `kube_ovn_join_cidr` and `kube_ovn_pods_cidr`, and the node
  network, which is also the NAT gateways' external network. For the pods:
  - with Calico or Flannel, reserve the pod CIDR, `10.244.0.0/16`;
  - with Cilium, reserve a `/16` and give the same value as `--reserved-pod-range`, which
    `--cloud-in-k8s` requires with `-c cilium`: `10.244.0.0/16` on a cluster built now,
    `10.0.0.0/16` on an older one. Not the whole `10.0.0.0/8`, which would overlap the
    chart's default auto-mode range (`10.128.0.0/20`), which it refuses. Cilium hands out
    its `/24`s in order, so a `/16` covers up to 256 nodes. The `cni` step fails, naming
    the node, when a node's range lies outside that `/16`, or when it cannot read every
    node's range. A cluster that outgrows one `/16` needs each `/16` its nodes use reserved,
    and `--no-pod-range-check` in place of `--reserved-pod-range`. There is no alert for it:
    kube-state-metrics, without a custom-resource configuration, and Cilium's metrics do not
    expose node pod ranges. After a change to these checks,
    `ansible/roles/cni/tests/pod-pool/run.sh` runs them off-cluster against the mocked
    cluster states of its `cases.yml`.
- **OVN's central databases run on the control plane** (labelled `kube-ovn/role=master`), one
  replica per manager, with the chart's default requests.
- **Multus is on the path of every new pod.** While its daemon is down on a node, pods
  scheduled there wait. Its memory limit is raised from the upstream 50Mi to 512Mi for that
  reason.
- **Project networks are closed to other pods**, by an admission policy the `multus` step
  installs before Multus itself, `cloud-in-k8s-networks`. Outside the platform's `cloud-*`
  namespaces, a pod may name Multus attachments of its own namespace only, by bare name (none
  at all in `kube-system`); it may not replace its default network, nor set the Kube-OVN
  annotations that pick its firewalling, subnet or address (`port_security`,
  `security_groups`, `logical_switch`, `ip_address`, `mac_address`, `ip_pool`). Kube-OVN's own NAT gateway pods
  (`vpc-nat-gw-*`) are let through. On a cluster **without** an external network, Multus
  also runs with namespace isolation. Not with one: a NAT gateway attaches to a project's
  network from `kube-system`, which isolation refuses. Adding an external network later
  turns isolation off and restarts the Multus daemons, at the next `multus` run. After a
  change to the policy, `ansible/roles/multus/tests/networks-policy/run.sh` (needs `go`)
  evaluates it off-cluster against the pods of its `cases.yaml`.
- **Virtual machines need hardware virtualisation on the workers** (`/dev/kvm`). The role
  does not fall back to emulation: it fails when no node offers `devices.kubevirt.io/kvm`.
- **No volume snapshots.** The cluster has no VolumeSnapshot CRDs. CDI clones volumes by
  copy (see below), and its import crons store their sources as volumes rather than snapshots.
- **CDI is told how to provision on local-path.** The `virtualization` step sets the
  StorageProfile of `virtualization_storage_class` (the default StorageClass, local-path) to
  CDI's own entry for it, `virtualization_storage_profile`: `ReadWriteOnce` Filesystem, clone
  strategy `copy`, import-cron format `pvc`, since there are no snapshots. Machines cannot
  live-migrate, and a disk is attached on the node that holds it only.

  The step owns the keys of `virtualization_storage_profile`: a hand edit of one lasts until
  the next run (other keys of the spec are left alone). For another backend, set
  `virtualization_storage_profile` in `group_vars/leader/virtualization`. The step fails when
  CDI does not list the sets in the profile's status, since imports would then fail.
- The Kube-OVN chart archive and the Multus, CDI and KubeVirt manifests are fetched at
  deploy time, each used only when it matches a checksum pinned in its role. The images
  they name are pinned by tag, as upstream publishes them.

### The external network of the NAT gateways

A Cloud NAT of the platform is a Kube-OVN NAT gateway: a pod with a second interface on a
network outside the cluster, where it holds the public address of the NAT. That network is
yours, so nothing about it is in this repository. Describe it with three flags, all of them
or none (without them no external network is created):

- `--nat-external-cidr` and `--nat-external-gateway`: the network the nodes themselves are
  on, and its router. The gateways reach it through the nodes' default-route interface, so it cannot be
  any other network: give the node network's own CIDR, not a range routed elsewhere. The
  script refuses a CIDR that does not contain the control-plane address and every node.
- `--nat-external-exclude-ips`: every address of that network that is **not** for NAT
  gateways, as comma-separated addresses or `first..last` ranges. Kube-OVN hands out
  whatever is left, to anything asking, so exclude all that is in use or served by DHCP:
  the nodes, the control-plane address, the router, every other host and the DHCP pool.
  What remains is the slice for NAT gateways.

```bash
# 192.0.2.200 to 192.0.2.254 go to NAT gateways
--nat-external-cidr 192.0.2.0/24 --nat-external-gateway 192.0.2.1 \
--nat-external-exclude-ips 192.0.2.1..192.0.2.199
```

The attachment names no interface, since uplinks differ per node: macvlan then takes each
node's default-route interface, and the run refuses a node whose `interface` is not that one.
The gateways attach through macvlan there, so each one shows a MAC address
of its own on that network. A plain Linux bridge on the host lets them through; a
switch or a virtual network that filters MAC addresses per port silently drops their traffic.
The resulting NetworkAttachmentDefinition and Subnet are both named
`ovn-vpc-external-network`, the value to give the chart as `networkBackend.externalSubnet`.

### Applying it to a live cluster

No step restarts a running pod, but the first one restarts the Cilium agents and the third
changes how every new pod gets its network. Apply one tag at a time and check before going
on. Every run carries `--cloud-in-k8s`, with Cilium `--reserved-pod-range` (the `/16` you
reserved in the platform, `10.0.0.0/16` on a cluster built before the pool was pinned), and,
if you use them, the `--nat-external-*` flags:

```bash
./deploy-to-baremetal … --cloud-in-k8s --reserved-pod-range <reserved /16> --ansible-tags cni
```

The check used after each step, a throwaway pod that must get an address from the primary
CNI's pool (see [where pods get their addresses](#where-pods-get-their-addresses)),
resolve a name and reach a Service:

```bash
kubectl run net-check --rm -it --restart=Never --image=busybox:1.37 -- \
  sh -c 'ip -4 addr show eth0 && nslookup kubernetes.default.svc.cluster.local \
         && nc -zv -w 3 kubernetes.default.svc.cluster.local 443'
```

1. **`cni`**
   ```bash
   kubectl -n kube-cilium get configmap cilium-config -o jsonpath='{.data.cni-exclusive}'   # false
   kubectl -n kube-cilium get daemonset cilium \
     -o jsonpath='{.spec.template.metadata.annotations.yakir\.io/cni-exclusive}'             # false: the agents were restarted with it
   kubectl -n kube-cilium rollout status daemonset/cilium
   kubectl -n kube-cilium exec daemonset/cilium -- cilium-dbg status --brief                # OK
   kubectl get ciliumnodes \
     -o jsonpath='{range .items[*]}{.metadata.name}{"\t"}{.spec.ipam.podCIDRs}{"\n"}{end}'  # every range inside the reserved /16
   ```
   Then the pod check, and every Argo CD application `Healthy`
   (`kubectl -n kube-gitops get applications`).
2. **`kubeovn`**
   ```bash
   kubectl -n kube-system get pods -l app.kubernetes.io/part-of=kube-ovn -o wide            # all Ready
   kubectl get subnets.kubeovn.io                                                           # ovn-default, join
   ls /etc/cni/net.d                # on a node: 05-cilium.conflist before 90-kube-ovn.conflist
   ```
   Then the three checks of step 1 again. Until Multus is installed the container runtime
   never selects Kube-OVN's file, so pod creation cannot be affected yet; what to watch is
   Cilium's own health and traffic between existing pods.
3. **`multus`**
   ```bash
   kubectl -n kube-system rollout status daemonset/kube-multus-ds
   ls /etc/cni/net.d                # on a node: 00-multus.conf first
   kubectl get network-attachment-definitions -A; kubectl get subnets.kubeovn.io            # if requested
   kubectl get validatingadmissionpolicy cloud-in-k8s-networks -o jsonpath='{.status.typeChecking}'   # no warning
   kubectl run policy-check --dry-run=server --image=busybox:1.37 \
     --annotations=k8s.v1.cni.cncf.io/networks=cloud-x/anything                              # denied
   ```
   The policy sees every new pod outside the platform's namespaces: the pod check below is
   also the proof it lets ordinary pods through.
   Then the pod check: the pod now comes up through Multus, and
   `kubectl get pod <name> -o jsonpath='{.metadata.annotations.k8s\.v1\.cni\.cncf\.io/network-status}'`
   names the primary CNI's network as its default. Step 1's checks again.
4. **`virtualization`**
   ```bash
   kubectl get cdi cdi; kubectl -n kubevirt get kubevirt kubevirt                           # Deployed
   kubectl get nodes -o custom-columns='NODE:.metadata.name,KVM:.status.allocatable.devices\.kubevirt\.io/kvm'
   ```
5. **`gitops`**
   ```bash
   kubectl -n kube-gitops get appproject ai-factory -o jsonpath='{.spec.destinations[*].namespace}'
   kubectl -n kube-gitops get appproject ai-factory -o jsonpath='{.spec.sourceRepos}'       # both repositories
   kubectl get namespace cloud-in-k8s --show-labels                                         # enforce=baseline
   kubectl get namespace gcloud-console --show-labels                                       # enforce=restricted
   kubectl get secret cloud-portal-oidc -n ai-identity; kubectl get secret cloud-portal-oidc -n gcloud-console
   kubectl get secret cloud-realm-admin -n ai-identity
   ```

### Reverting

In reverse order, each step on its own. Remove the platform's chart and its `cloud-*`
namespaces first.

- **`gitops`**: run the tag again without `--cloud-in-k8s`, then delete the `cloud-in-k8s`
  and `gcloud-console` namespaces, which the role created and does not remove.
- **`virtualization`**: delete the resources, let the operators finish, then delete the
  operators with the release manifests the role applied:
  ```bash
  kubectl -n kubevirt delete kubevirt kubevirt --wait
  kubectl delete -f https://github.com/kubevirt/kubevirt/releases/download/v1.10.0/kubevirt-operator.yaml
  kubectl delete cdi cdi --wait
  kubectl delete -f https://github.com/kubevirt/containerized-data-importer/releases/download/v1.67.0/cdi-operator.yaml
  ```
- **`multus`**:
  ```bash
  kubectl delete subnets.kubeovn.io ovn-vpc-external-network
  kubectl -n kube-system delete network-attachment-definitions ovn-vpc-external-network
  kubectl delete -f https://raw.githubusercontent.com/k8snetworkplumbingwg/multus-cni/v4.3.2/deployments/multus-daemonset-thick.yml
  kubectl delete validatingadmissionpolicybinding,validatingadmissionpolicy cloud-in-k8s-networks
  ```
  Deleting the binding alone disarms the policy in a hurry.
  Then make sure `/etc/cni/net.d/00-multus.conf` is gone from every node, and remove it
  where it is not: as long as it is there the container runtime calls a plugin that no
  longer answers.
- **`kubeovn`**: Kube-OVN's own uninstall procedure, with the file name this install uses.
  ```bash
  helm -n kube-system uninstall kube-ovn
  kubectl label nodes --all kube-ovn/role-
  # on every node
  rm -rf /var/run/openvswitch /var/run/ovn /etc/origin/openvswitch /etc/origin/ovn \
         /etc/cni/net.d/90-kube-ovn.conflist /var/log/openvswitch /var/log/ovn /var/log/kube-ovn
  ```
  Kube-OVN recommends rebooting each node afterwards, to clear its interface and its
  iptables and ipset rules: drain and reboot them one at a time.
- **`cni`**: only once Multus and Kube-OVN are gone, run the tag without `--cloud-in-k8s`
  and `--reserved-pod-range` or `--no-pod-range-check` (it is refused while the Multus daemon is still there). Cilium takes the CNI directory
  back and its agents restart once more.

## GPU devices (DRA)

`deploy-to-baremetal --gpu` makes the node's AMD GPUs allocatable to pods through
[Dynamic Resource Allocation](https://kubernetes.io/docs/concepts/scheduling-eviction/dynamic-resource-allocation/):
a pod claims GPUs with a ResourceClaim, and the container runtime injects their device nodes
through CDI. No hostPath, no privileged pod, no PCI address in a manifest. The `gpu` role
(tag `gpu`) does the following:

- **GPU nodes**: with a nodes file, the nodes with `gpu: true`; with the single-host flags,
  the node, when `--gpu` is given. They are labelled `node-restriction.kubernetes.io/yakir-gpu=true` (the others lose the
  label), and when some node has no GPU the driver's kubelet plugin runs only on the labelled ones.
- **Checks first, installs nothing on failure**: the API server serves `resource.k8s.io/v1`,
  every GPU node has the `amdgpu` kernel driver loaded (`/sys/class/kfd`), and cri-o on every GPU node
  lists `/var/run/cdi` (or `/run/cdi`) in its `cdi_spec_dirs` (`crio status config`). That is
  cri-o's default; the driver writes its CDI specs there. The chart archive is checked before
  anything is applied to the cluster.
- **Installs AMD's [`k8s-gpu-dra-driver`](https://github.com/ROCm/k8s-gpu-dra-driver)** v1.1.0 in
  `kube-amd-gpu`, at Pod Security `privileged` (its kubelet plugin runs privileged, with the host's
  `/dev`, `/sys` and `/lib/modules`). The chart archive is installed only if it matches the sha256
  pinned in `roles/gpu/vars/main.yml`, and both its images are pinned by digest there. Bump all
  three with `global_gpu_dra_driver_version`.
- **Creates the DeviceClass `gpu.amd.com`**, with no extended-resource mapping: a GPU is taken
  through a claim only, never by an `amd.com/gpu` limit. No partitioning, no webhook.
- **Checks last** that the plugin pods are Ready and that the driver publishes at least one
  device in a ResourceSlice.
- **Installs the claim recovery job** on every GPU node (see below).

The same switch enables node_exporter's `drm` collector: `node_drm_memory_vram_used_bytes`,
`node_drm_memory_vram_size_bytes` and `node_drm_gpu_busy_percent` per amdgpu card. The cards
must be bound to the host's `amdgpu` kernel driver; the role does not touch the host.

A workload that takes every GPU of the node:

```yaml
apiVersion: resource.k8s.io/v1
kind: ResourceClaimTemplate
metadata:
  name: all-gpus
spec:
  spec:
    devices:
      requests:
        - name: gpus
          exactly:
            deviceClassName: gpu.amd.com
            allocationMode: All
---
# in the pod spec
spec:
  resourceClaims:
    - name: gpus
      resourceClaimTemplateName: all-gpus
  containers:
    - name: engine
      resources:
        claims:
          - name: gpus
```

The devices are handed to the pod's user, so a non-root container with every capability dropped
can use them without a `render` supplemental group. Scaling the workload to 0 releases the claim.

### GPU claim recovery

After a reboot the kubelet can start a GPU pod before the driver has prepared its claim again,
or the card numbering moves (the driver names devices after their DRM minor): the pod then
waits in `CreateContainerError` on `unresolvable CDI devices` until it is deleted. A timer on
every GPU node, `yakir-gpu-claim-recovery.timer` (two minutes after boot, then every minute),
runs `/usr/local/libexec/yakir-gpu-claim-recovery`, which deletes such pods so their controller
recreates them with a new claim. It acts only on pods of its own node, with the node's own
credentials (`/etc/kubernetes/kubelet.conf`), and only on a pod that holds a resource claim, has
a controller, is older than two minutes and has a container waiting on that error. A node that
stops being a GPU node while others keep theirs loses the timer at the next run; when no GPU
node is left the `gpu` role is skipped, so remove it by hand (see [Reverting](#reverting-1)).

```bash
systemctl list-timers yakir-gpu-claim-recovery.timer
journalctl -u yakir-gpu-claim-recovery        # the pods it deleted, and why
```

### Applying it to a live node

Add `--gpu` to the usual command line and replay:

```bash
./deploy-to-baremetal <your usual flags> --gpu --ansible-tags gpu,monitoring,gitops
kubectl get resourceslices -o wide        # one slice per node, driver gpu.amd.com
kubectl get deviceclass gpu.amd.com
```

Keep `--gpu` on every later run, like `--cloud-in-k8s`: without it the `gpu` role is skipped
(nothing is uninstalled) and a `monitoring` replay drops the drm collector.

### Reverting

Stop the workloads holding a GPU claim first, then:

```bash
helm -n kube-amd-gpu uninstall k8s-gpu-dra-driver
# the uninstall leaves the driver's state behind
kubectl delete resourceslices --field-selector spec.driver=gpu.amd.com
# on every node
sudo rm -f /var/run/cdi/k8s.gpu.amd.com-gpu_common.yaml
sudo rm -rf /var/lib/kubelet/plugins/gpu.amd.com
kubectl delete namespace kube-amd-gpu
# on every GPU node
sudo systemctl disable --now yakir-gpu-claim-recovery.timer
sudo rm -f /etc/systemd/system/yakir-gpu-claim-recovery.{service,timer} \
  /usr/local/libexec/yakir-gpu-claim-recovery
sudo systemctl daemon-reload
sudo systemctl reset-failed yakir-gpu-claim-recovery.service
```

Then replay `--ansible-tags monitoring` without `--gpu` to drop the drm collector.

## Development

This repository is set up for agent-driven, spec-driven development with
[OpenSpec](https://github.com/Fission-AI/OpenSpec). It works the same in Claude Code, opencode and
Antigravity (`agy`), with no configuration needed in your home directory:

| Path | Contents |
|---|---|
| `CLAUDE.md`, `AGENTS.md` | Rules for every coding agent (project rules, workflow, dev rules, style, no personal data). |
| `.agents/` | Skills shared by every harness (`new-task`, `post-impl-check`, `push-pr`, `openspec-*`), and the agents and rules for `agy`. |
| `.claude/` | Claude Code agents, settings, lint hooks, helper scripts, and links to the shared skills. |
| `.opencode/` | The agents for opencode. |
| `openspec/` | Specs and in-flight changes. |
| `.github/workflows/` | `ansible-lint` (job `build`; collections from Galaxy, or from GitHub at pinned commits when Galaxy fails, `.github/scripts/install-collections.sh`) and `lint` (shellcheck and the release script test), both on the cluster's runners (`runs-on: yakir`); `openspec-archive` (archives merged changes), `release` (releases merged PRs) and `release-notes` (checks a PR's notes). |
| `.github/dependabot.yml` | Weekly updates for GitHub Actions, pip and the Go test module. |

Start a task with `/new-task <what you want>` (Claude Code) or by asking the agent to run the
`new-task` skill. Prerequisites: `git`, `gh` (authenticated), the `openspec` CLI, and the lint
tools of the files you touch (`ansible-lint` from the `venv`, `shellcheck`).

The `openspec-archive` workflow needs the `OPENSPEC_ARCHIVE_TOKEN` repository secret: a
fine-grained token with *Contents* and *Pull requests* read/write on this repository, stored
with `gh secret set OPENSPEC_ARCHIVE_TOKEN` (it prompts for the value).

### Releases

Every PR merged into `main` is released according to its title's conventional type:

| PR title | Release |
|---|---|
| `feat: …` / `feat(scope): …` | minor: `v1.24.0` → `v1.25.0` |
| `fix: …` | patch: `v1.25.0` → `v1.25.1` |
| `<type>!: …` | major: `v1.25.1` → `v2.0.0` |
| `chore`, `ci`, `docs`, `refactor`, `test`, … | none; its notes go into the next release |

The type is read from the merge commit (squash subject, or a merge commit's PR title), so merge with
**squash**; a rebase merge releases each of its feat/fix commits separately. Title a CI-only fix
`ci:`, not `fix(ci):`.

A PR writes its release notes as one-line bullets under `### Improvement` or `### Bug Fix` in
[`CHANGELOG/unreleased.md`](CHANGELOG/unreleased.md), never under a version number; the
`release-notes` check refuses a `feat` or `fix` PR that adds none. On merge, the `release`
workflow tags the merge commit `vX.Y.Z` (annotated), publishes a GitHub release made of the bullets
added since the previous release, and moves them into `CHANGELOG/CHANGELOG-X.Y.md` through a
`chore(release)` PR it merges itself, with the same `OPENSPEC_ARCHIVE_TOKEN` secret. Each run
catches up: it releases every merged feat/fix commit since the latest tag that has none yet, and
folds every release still missing from the changelog, so a cancelled or failed run is made good by
the next one (or by *Re-run*).
Past releases: one `CHANGELOG/CHANGELOG-X.Y.md` per minor, newest first, and the
[GitHub releases](../../releases). `.github/scripts/release.sh` holds the rules
(`bump`, `next`, `notes`, `fold`, `section`) and `.github/scripts/release-test.sh` tests them.
The four release files are verbatim copies of a shared source kept with the maintainer's agent
settings: don't edit them here. The release title comes from the repository variable
`RELEASE_NAME` (`Yakir`).

## TODO

- The CIS benchmark checks still reported as failed by the `bench` role


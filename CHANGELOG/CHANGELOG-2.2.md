# v2.2.4

## Changes by Kind

### Bug Fix

- etcd runs as a non-root `etcd` user and owns its data directory (CIS 1.1.12)
- The API server verifies kubelet serving certificates, now approved by kubelet-csr-approver at install and at every renewal (CIS 1.2.5)
- Profiling is off on the API server, controller manager and scheduler (CIS 1.2.15, 1.3.2, 1.4.1)
- The kubelet unit, kubeadm's drop-in and the kubelet configuration are mode 0600 (CIS 4.1.1, 4.1.9)
- `/etc/kubernetes/kubeadm.conf`, which holds the bootstrap token, is root-only (0600), and only the inventory's nodes may request a kubelet serving certificate
- The bench role runs the configured CIS 1.12 benchmark instead of 1.8, and shows the failed checks


# v2.2.3

## Changes by Kind

### Bug Fix

- A GPU pod left waiting on unresolvable CDI devices after a reboot is now replaced by a timer on its node, so it gets a fresh claim without a manual delete


# v2.2.2

## Changes by Kind

### Bug Fix

- Removing the old yakir lines from `/etc/sysctl.conf` leaves one backup of the file per role, not one per line


# v2.2.1

## Changes by Kind

### Bug Fix

- The sysctls the deployment sets now survive a reboot: they live in `/etc/sysctl.d/60-yakir-*.conf` (recent Ubuntu no longer reads `/etc/sysctl.conf`), and `net.ipv4.conf.all.rp_filter` is 0 with Cilium, so a replay no longer flips it


# v2.2.0

## Changes by Kind

### Improvement

- Several nodes: `--nodes-file` lists a control-plane node that also runs workloads and any workers, each with its own interface, volume directory and GPU flag; the single-host flags still describe a one-node cluster
- `--add-node <host>` joins a worker of the nodes file with a full, idempotent run, and refuses a host that is already a Kubernetes node
- The control plane stays schedulable when workers join, so nothing is evicted from it
- Nodes admit each other's cluster ports (kubelet, VXLAN, Cilium health, node-exporter, the API, Kube-OVN's tunnel and databases) through ufw, from the other nodes' addresses only
- local-path keeps each node's volumes under that node's directory, and the AMD DRA driver runs only on the nodes marked `gpu: true`
- The cloud-in-k8s external network attaches through each node's default-route interface, checked before anything runs


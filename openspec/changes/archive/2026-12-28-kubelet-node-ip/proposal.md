# Proposal

## Why

The kubelet has no `--node-ip`, so it registers the first IPv4 address of the interface that holds the default
route. On the bare-metal node that interface also carries the ingress address as a static `/32`, which is there
before DHCP hands out the host address at boot: after a reboot the node's InternalIP became the ingress address.
Kube-OVN's `ovn-central` binds its databases to that address while `kube-ovn-controller` dials the host address
it was installed with, so the controller and `kube-ovn-cni` crash-looped, and the kubelet kept filing serving
certificate requests for the new address that nothing approves. A Vagrant node has the same exposure (NAT first
interface), and a libvirt manager carries the keepalived VIP on its only interface.

## What Changes

- **`k8s` role**: before `kubeadm init` and `join`, every node gets `KUBELET_EXTRA_ARGS=--node-ip=<k8s_node_ip>`
  in `/etc/default/kubelet`, the override file kubeadm's systemd drop-in reads and never rewrites; a running
  kubelet is restarted only when the file changed. Its own `kubelet-node-ip` tag lets a live cluster take it
  without a control-plane replay.
- **`k8s_node_ip`** is defined for every node as the address Ansible reaches it on (`ansible_host`); for managers
  this is the value it already had.
- **README**: the bare-metal caveats explain that a node which registered another address keeps host-network
  pods on it until they are recreated, and how to do that for Kube-OVN.
- **CHANGELOG**.

## Capabilities

### New Capabilities

### Modified Capabilities

- `baremetal-deployment`: adds a requirement that the node registers its host address, never the ingress
  address; the same rule applies to every node of a VM cluster.

## Impact

- Branch: `fix/kubelet-node-ip`.
- Files: `ansible/group_vars/all/k8s`, `ansible/roles/k8s/{tasks/main.yml,tasks/node_ip.yml}`,
  `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
- A node already registered with its `ansible_host` sees no restart. A node registered with another address
  (bare metal after the flip, Vagrant nodes) has its kubelet restarted once and its InternalIP changed; its
  host-network pods keep the old pod IP until recreated, and the kubelet asks for a new serving certificate.
- Out of scope: an approver for kubelet serving certificate renewals (today only `postinstall` approves, once).

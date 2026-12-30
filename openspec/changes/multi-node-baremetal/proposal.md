## Why

`deploy-to-baremetal` builds a one-host cluster from command-line flags. The target is a home
server running the control plane, workloads and GPUs, plus a second server that only runs
workloads. As it stands, adding a worker would also taint the control plane `NoSchedule`
(`k8s_controlplane_schedulable` is true only without workers): every pod would leave the home
server, the GPU engine and the volumes pinned to its disks included.

## What Changes

- **`--nodes-file <path>`**: a YAML file the operator owns (gitignored), listing the nodes. Each
  entry gives `host` (address), `role` (`controlplane+worker` or `worker`), `interface` (the
  node's uplink), `local_path_dir`, and optionally `gpu`, `ssh_user` and `ssh_key`. Exactly one
  node is the control plane, and it comes first. It keeps the ingress address, HAProxy and the
  API, as today. The script checks the file, reads each node's hostname over SSH, and writes the
  inventory. **BREAKING for nobody**: without `--nodes-file`, today's single-host flags
  (`--host-ip`, `--ingress-interface`, `--local-path-dir`, `--ssh-user`, `--ssh-key`, `--gpu`)
  still build a one-node file. Giving both is refused.
- **`--add-node <host>`**: checks that the host is in the nodes file and not yet in a cluster,
  then runs the full, idempotent playbook, which joins it.
- **The control plane's taint follows its role**: `controlplane+worker` stays schedulable
  whatever the number of workers.
- **Per-node settings**: the pod-spoofing ufw rule uses each node's `interface`. local-path gets
  one `nodePathMap` entry per node (its `local_path_dir`). Nodes with `gpu: true` are labelled
  `node-restriction.kubernetes.io/yakir-gpu=true`, and the AMD DRA driver's kubelet plugin runs only there. `--gpu` is on
  when any node has `gpu: true`.
- **Node-to-node firewall**: on every node with an active ufw, rules (comment `yakir nodes`)
  admit from the other nodes' host addresses only: kubelet 10250/tcp, Cilium VXLAN 8472/udp,
  Cilium health 4240/tcp, node-exporter 9100/tcp. With `--cloud-in-k8s`, also Kube-OVN Geneve
  6081/udp and, on the control plane, the OVN databases 6641-6644/tcp. The control plane also
  admits 6443/tcp on the ingress address from the nodes. SSH rules stay the owner's.
- **cloud-in-k8s external network on every node**: the macvlan attachment no longer names an
  interface (a NetworkAttachmentDefinition is cluster-wide), so each node uses its
  default-route interface. The preflight checks, on each node, that its `interface` is the
  default-route one and that its address is inside `--nat-external-cidr`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deploy-tooling`: nodes file, `--add-node`, single-host flags kept as a shortcut.
- `baremetal-deployment`: taint by role, per-node uplink and volume directory, node-to-node firewall.
- `secondary-pod-networks`: the external network attaches through each node's default-route interface.
- `gpu-devices`: the DRA driver runs only on nodes marked `gpu: true`.

## Impact

- Branch: `feat/multi-node-baremetal`. Release: minor (`feat:`).
- Files: `deploy-to-baremetal`, `deploy-lib.sh` (node and CNI checks, tested by
  `tests/deploy-lib-test.sh`), a new `deploy-nodes.py` (validates the file and
  writes the inventory), `.gitignore` (`nodes.yml`), `ansible/group_vars/all/{topology,k8s,baremetal_host}`,
  roles `baremetal_host` (preflight, firewall), `k8s` (taint), `csi` (node map), `multus`
  (attachment), `gpu` (node selector, label), README, CHANGELOG.
- The running single-node cluster: a replay with today's flags changes two things once, the
  node's `node-restriction.kubernetes.io/yakir-gpu=true` label and, with the external network, its attachment losing
  `master`. Adding the second server is a new run with a nodes file (task 6.x, with the
  owner's go).
- `-c calico` is refused with several nodes; the tunnels between nodes trust the LAN.
- Out of scope: several control-plane nodes, removing a node (documented by hand: drain,
  `kubectl delete node`, `kubeadm reset`), mounting disks (MR 5).

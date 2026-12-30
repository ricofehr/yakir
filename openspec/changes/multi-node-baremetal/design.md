## Context

`deploy-to-baremetal` takes one host from flags, reads its hostname over SSH and writes a
one-host `ansible/baremetalinventory` (`man01` = `leader` = `managers`, empty `nodes`).
`group_vars/all/topology` already derives managers and workers from the inventory groups, and
the Cilium operator replica count already follows the node count. Per-host values are global
today: `global_local_path_dir`, `baremetal_host_ingress_interface`, `global_gpu_enabled`,
`multus_external_interface`. `k8s_controlplane_schedulable` is true only without workers.

## Goals / Non-Goals

**Goals:** a control-plane+worker node and any number of workers, from one file the operator
owns; today's invocation unchanged; adding the second server by `--add-node`.

**Non-Goals:** several control-plane nodes (no VIP or load balancer), removing a node
automatically, preparing disks (MR 5), different SSH ports per node.

## Decisions

1. **Nodes file → inventory host variables.** A small Python script, `deploy-nodes.py` (stdlib
   + PyYAML, which the venv already has through Ansible), validates the file, and writes the
   inventory with per-host variables `yakir_role`, `yakir_interface`, `yakir_local_path_dir`,
   `yakir_gpu`, `ansible_user`, `ansible_ssh_private_key_file`. The shell script keeps the flag
   parsing and hostname reads. Validation in Python is far simpler to get right than in bash.
   The single-host flags are turned into the same one-node structure, so there is one code path.
   The script then derives everything from the inventory: it no longer passes the interface, the
   volume directory or the GPU switch as extra variables.
2. **Per-host values replace the globals where they differ per node.** `baremetal_host_local_path_dir`
   and the spoofing rule's interface read `yakir_local_path_dir` / `yakir_interface`.
   `global_gpu_enabled` becomes "any node has `yakir_gpu`". `global_local_path_dir` stays as the
   control plane's value (local-path's default entry).
3. **Taint follows the control plane's role.** `k8s_controlplane_schedulable` is
   `hostvars[man01].yakir_role == 'controlplane+worker'`. The only role allowed for the control
   plane is that one, so in practice it is always schedulable. The variable keeps the door open
   for a dedicated control plane later without another rework.
4. **local-path `nodePathMap`**: the default entry is the control plane's path, plus one entry
   per node whose directory differs, keyed by node name (a single node keeps today's map).
5. **GPU nodes**: the `gpu` role labels the marked nodes `node-restriction.kubernetes.io/yakir-gpu=true` (and removes the label
   from the others). The chart's kubelet plugin gets that `nodeSelector` only when some node is
   not marked: a cluster of GPU nodes keeps its release values, so the running driver is not
   upgraded and its plugin not restarted. The `gpu` role's host prechecks run on the marked
   nodes only.
6. **Firewall between nodes**: rules in `baremetal_host/tasks/firewall.yml`, looped over the other
   nodes' addresses × the ports (`baremetal_host_peer_ports`), comment `yakir nodes`; a single
   node has no peers, so no rule. 6443 is admitted from the nodes on the control plane whatever
   the destination address: a worker's kubelet uses the ingress address, its masqueraded pods
   the API Service's endpoint. Pod traffic to another node leaves masqueraded to the node's own
   address, which the peer rules admit: each node therefore refuses, as routed traffic still
   carrying its pod source, pods to the other nodes on the peer ports that are not in
   `baremetal_host_pod_ports` (tunnels, Cilium health, OVN databases).
7. **External network**: the macvlan attachment drops `master`, so the CNI takes each node's
   default-route interface. The `multus` role, before deploying Multus, reads every node's
   default route (delegated `setup`) and compares it with `yakir_interface`: in that role, so a
   replay of `--ansible-tags multus` checks too. `deploy-to-baremetal` checks every node address
   against `--nat-external-cidr`, and refuses Calico on several nodes (its BGP and IP-in-IP are
   not opened between nodes; Flannel and Cilium tunnel over VXLAN, which is).
8. **`--add-node`** is a guard, then the same full run: the host must be in the file and must not
   have `/etc/kubernetes/kubelet.conf` (read over SSH). The join path in the `k8s` role already
   exists (play 3).

## Risks / Trade-offs

- **The tunnels trust the LAN**: 8472/udp and 6081/udp are admitted by source address, which a
  machine on the same network can forge. The nodes' network must be trusted; encrypting the
  tunnels (Cilium WireGuard, Kube-OVN SSL) is left for later and documented as a caveat.
- **A replay on the running single node changes two things once**: the node gets the
  `node-restriction.kubernetes.io/yakir-gpu=true` label, and with `--cloud-in-k8s --nat-external-cidr` the attachment loses
  its `master` (same interface in practice: the check refuses otherwise).

- **The running cluster's replay must be a no-op** with today's flags: the variables keep their
  current values on one node. Check by rendering a single-host run (`--check --diff`-like render
  harness) and by the live replay.
- **Port list between nodes may be short**: a missing port shows as a stuck pod or a red health
  check when the worker joins. The live check (task 6.x) watches Cilium health, Kube-OVN pods and
  node-exporter scrapes, and the list is a variable.
- **`master`-less macvlan on an existing node**: where the default route already leaves through the
  interface the flags named, NAT gateways keep working. The check refuses any node where that
  doesn't hold.
- **Existing NAT gateway pods** keep their old attachment until recreated. None run today.

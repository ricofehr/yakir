# Tasks

## 1. Role

- [x] 1.1 `group_vars/all/k8s`: `k8s_node_ip: "{{ ansible_host }}"` (every node); keep the role default
- [x] 1.2 `k8s` role `tasks/node_ip.yml`: assert `k8s_node_ip` is a non-loopback IPv4 address (the role default is `127.0.0.1`); `lineinfile` `^KUBELET_EXTRA_ARGS=` → `KUBELET_EXTRA_ARGS=--node-ip={{ k8s_node_ip }}` in `/etc/default/kubelet`, notify `Restart kubelet service`, flush handlers
- [x] 1.3 `tasks/main.yml`: import `node_ip.yml` before `kubeadm.yml`, tags `kubelet-node-ip`

## 2. Docs

- [x] 2.1 README bare-metal caveats: the node registers `--host-ip`; a node that registered another address keeps host-network pods on it until recreated (Kube-OVN pods in order: `ovn-central`, `ovs-ovn`, `kube-ovn-controller`, `kube-ovn-monitor`, `kube-ovn-cni`, `kube-ovn-pinger`) and files a serving certificate request to approve
- [x] 2.2 CHANGELOG bug fix

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean; `openspec validate kubelet-node-ip --strict`
- [x] 3.2 After merge, `deploy-yakir --ansible-tags kubelet-node-ip` on the bare-metal node: the task reports no change (line already set by hand), kubelet not restarted, InternalIP is the host address

## Live notes

- 3.1: also dry-run (`--check --diff`) against the bare-metal node with its line already set by hand: `ok`, no change, no restart; `k8s_node_ip=127.0.0.1` is refused by the assert.
- 3.2: run on the bare-metal node after the merge: `ok=5 changed=0`, kubelet not restarted, InternalIP is the host address.

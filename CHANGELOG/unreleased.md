# Unreleased

## Changes by Kind

### Improvement

- Several nodes: `--nodes-file` lists a control-plane node that also runs workloads and any workers, each with its own interface, volume directory and GPU flag; the single-host flags still describe a one-node cluster
- `--add-node <host>` joins a worker of the nodes file with a full, idempotent run, and refuses a host that is already a Kubernetes node
- The control plane stays schedulable when workers join, so nothing is evicted from it
- Nodes admit each other's cluster ports (kubelet, VXLAN, Cilium health, node-exporter, the API, Kube-OVN's tunnel and databases) through ufw, from the other nodes' addresses only
- local-path keeps each node's volumes under that node's directory, and the AMD DRA driver runs only on the nodes marked `gpu: true`
- The cloud-in-k8s external network attaches through each node's default-route interface, checked before anything runs


### Bug Fix


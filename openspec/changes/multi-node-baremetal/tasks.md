## 1. Nodes file and deploy script

- [x] 1.1 `deploy-nodes.py`: load and validate the nodes file (roles, order, unique IPv4 hosts, interface names, absolute paths, gpu bool), take the hostnames read by the shell script, refuse invalid or duplicate names, write `ansible/baremetalinventory` with the per-host variables; also builds the one-node file from the single-host flags
- [x] 1.2 `deploy-to-baremetal`: `--nodes-file`, `--add-node`; refuse mixing with single-host flags; read each node's hostname over SSH (per-node user and key); `--add-node` guard (in the file, no `/etc/kubernetes/kubelet.conf`); `--nat-external-cidr` must contain every node address; `--gpu` derived from the file
- [x] 1.3 `.gitignore`: `nodes.yml`; `nodes.yml.example` with documentation addresses
- [x] 1.4 Unit tests for `deploy-nodes.py` (valid file, each refusal, single-host equivalence), run in the `lint` job

## 2. Topology and per-host values

- [x] 2.1 `group_vars/all/topology`, `k8s`, `baremetal_host`, `global`: `k8s_controlplane_schedulable` from the control plane's role; per-host local-path dir and interface; `global_gpu_enabled` from the nodes
- [x] 2.2 `csi`: `nodePathMap` with one entry per node
- [x] 2.3 `gpu`: label `node-restriction.kubernetes.io/yakir-gpu=true` on marked nodes (and off the others), kubelet plugin `nodeSelector`, prechecks only on marked nodes

## 3. Firewall and networks

- [x] 3.1 `baremetal_host/firewall.yml`: spoofing rule on `yakir_interface`; `yakir nodes` rules between nodes (list in defaults); 6443 on the ingress address from every node
- [x] 3.2 `multus`: attachment without `master`; `baremetal_host` preflight: `yakir_interface` is the default-route interface when the external network is set

## 4. Docs

- [x] 4.1 README: nodes file format, `--add-node` (and the GPU plugin restart it may cause), removing a node by hand with its firewall rules, firewall ports, the second server example with documentation addresses
- [x] 4.2 CLAUDE.md (topology paragraph), `CHANGELOG/unreleased.md` Improvement bullets

## 5. Checks

- [x] 5.1 `ansible-lint`, `shellcheck`, `black`/`flake8` on the script, the unit tests, `release-test.sh`, `openspec validate --strict`
- [x] 5.2 Render harness (local, not committed): a one-node and a two-node inventory render the per-node variables (interface, volume dir, taint, peers and peer ports, node map, GPU hosts, label patch, Helm values); `tests/deploy-lib-test.sh` covers the node, CNI and NAT checks

## 6. Live check (after merge, with the owner's go)

- [ ] 6.1 Replay on the control-plane host with its current single-host wrapper: only the known every-run tasks change, plus once the `node-restriction.kubernetes.io/yakir-gpu=true` label and the external network attachment losing `master` (`kubectl -n kube-system get net-attach-def ovn-vpc-external-network -o yaml`); no `yakir nodes` rule; a second replay changes nothing new
- [ ] 6.2 Write the operator's nodes file (home server `controlplane+worker` with `gpu: true`; second server `worker`) and switch the wrapper to it; replay: no change
- [ ] 6.3 `--add-node` the worker (its volume directory mounted from fstab first): it joins Ready; the control plane stays schedulable and no pod moves; `cilium-health status` green on both nodes; `ufw status` on each lists `yakir nodes` rules from the other's address only and the worker's spoofing rule names its own interface; the DRA plugin runs on the GPU node only and the LLM engine pod is Running afterwards (delete it if its claim went stale); a test pod on the worker reaches the API and DNS, gets a local-path volume under the worker's directory, and from it `nc -uzv <control-plane> 8472` and `nc -zv <control-plane> 6641` are refused while 6443 answers, and the backup endpoint and the factory registry (80/443 on the control-plane host) answer; a replay changes nothing

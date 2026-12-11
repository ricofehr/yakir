# Tasks

## 1. One pod CIDR variable

- [x] 1.1 Add `global_k8s_pod_cidr: "10.244.0.0/16"` to `ansible/group_vars/all/global`
- [x] 1.2 Map `k8s_pod_cidr` in `ansible/group_vars/all/k8s`, default it in `ansible/roles/k8s/defaults/main.yml`, and use it for `podSubnet` in `ansible/roles/k8s/templates/kubeadm.conf.j2`
- [x] 1.3 Map `cni_pod_cidr` in `ansible/group_vars/leader/cni`, default it in `ansible/roles/cni/defaults/main.yml`, and use it in `ansible/roles/cni/templates/calico-custom-resources.yml.j2`, for Flannel's `podCidr` in `ansible/roles/cni/tasks/flannel.yml`, and for `ipv4NativeRoutingCIDR` in `ansible/roles/cni/tasks/cilium.yml`
- [x] 1.4 Refuse a pod CIDR that is not an IPv4 network from `/8` to `/24` (octets, leading zeros, host bits): in `ansible/roles/k8s/tasks/kubeadm.yml` before `kubeadm init`, and in `ansible/roles/cni/tasks/main.yml`

## 2. Cilium pool

- [x] 2.1 In `cilium.yml`, before "Deploy Cilium": read `cilium-config`; when the Cilium DaemonSet exists or the ConfigMap holds a pool, set `cni_cilium_pool` and `cni_cilium_pool_mask` from it, otherwise `[cni_pod_cidr]` and `24`
- [x] 2.2 When Cilium runs, fail unless the pool is a non-empty list of IPv4 CIDRs and the mask a number from 16 to 30
- [x] 2.3 Pass both to the Helm release (`ipam.operator.clusterPoolIPv4PodCIDRList`, `ipam.operator.clusterPoolIPv4MaskSize`)
- [x] 2.4 Print a message, only when the pool in force differs from `[cni_pod_cidr]`, saying the pool is kept and that a rebuild moves it

## 3. Guard on the range given to the platform

- [x] 3.1 Add `cni_cilium_reserved_pod_range: ""` and `cni_cilium_check_reserved_pod_range: false` to the cni defaults; map the latter to `global_cloud_in_k8s_enabled` in `group_vars/leader/cni`
- [x] 3.2 `deploy-to-libvirt --reserved-pod-range`: a `/16` without leading zeros, only with `--cloud-in-k8s -c cilium`, required there unless `--no-pod-range-check` (which excludes it and passes `cni_cilium_check_reserved_pod_range=false`), passed as `cni_cilium_reserved_pod_range`
- [x] 3.3 After "Wait for cilium pods become ready", when the check is on: fail on an empty or non-`/16` range; list CiliumNodes and Nodes; fail when the API is not served, the name sets differ, or a CiliumNode's pod ranges are absent, null or empty (naming those nodes); fail on an IPv4 pod range outside the `/16`, naming the node, its range, and the expected range, and saying how to get out when the nodes span several `/16`s

## 4. Docs

- [x] 4.1 README: the `--reserved-pod-range` flag and example; a "Where pods get their addresses" section; in the cloud-in-k8s section, the range to reserve per CNI plugin, the guard, and why there is no alert; the flag in the rollout and revert steps
- [x] 4.2 README, rollout steps: add the CiliumNode pod-range `kubectl` check
- [x] 4.3 CHANGELOG-1.5 entries
- [x] 4.4 Update the `kube_ovn` defaults comment on Cilium's pool, and mention Flannel in the `global_k8s_pod_cidr` comment

## 5. Verify

- [x] 5.1 `cd ansible && ansible-lint` clean; `shellcheck deploy-to-libvirt` clean
- [x] 5.2 Commit `ansible/roles/cni/tests/pod-pool/` (`run.sh`, `build.py`, `cases.yml`): the pod CIDR check, pool tasks and guard, taken from the role, against 15 mocked cluster states with expected outcomes; all pass, and a flipped expectation or a disabled check makes it fail
- [x] 5.3 Exercise the `deploy-to-libvirt` flag checks on a truncated copy of the script, including `--no-pod-range-check`, a non-Cilium CNI and leading zeros
- [x] 5.4 Grep the diff and the change folder for personal or lab data

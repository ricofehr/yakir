# v1.17.0

## Changes by Kind

### Improvement

- Declare the pod CIDR once (global_k8s_pod_cidr, default 10.244.0.0/16) for kubeadm, Calico, Flannel and Cilium, and refuse a value that is not an IPv4 CIDR
- Pin Cilium's cluster pool to the pod CIDR on a fresh install, and hand a running Cilium its own pool and mask size back unchanged, saying so when it differs, since changing them re-addresses every pod; refuse to guess when a running Cilium's pool cannot be read
- Add deploy-to-libvirt --reserved-pod-range, the /16 of pod addresses given to the cloud-in-k8s platform, required by --cloud-in-k8s with Cilium unless --no-pod-range-check is given
- Fail the cni step, with cloud-in-k8s on, when a node's pod range lies outside that /16, or when not every node's range can be read
- Add an off-cluster test of the pod CIDR check, the Cilium pool and the node pod range guard (roles/cni/tests/pod-pool/run.sh)

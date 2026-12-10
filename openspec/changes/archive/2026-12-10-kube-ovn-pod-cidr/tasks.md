# Tasks

## 1. Kube-OVN ranges

- [x] 1.1 Set `kube_ovn_pods_cidr` to `100.65.0.0/16` and `kube_ovn_pods_gateway` to `100.65.0.1` in `ansible/roles/kube_ovn/defaults/main.yml`, with the reason in its comment; verified by `ansible-lint` and by `helm template` of the pinned chart with those values.
- [x] 1.2 README: the reserved ranges, the note on Cilium's pool and `compute.reservedRanges`, and the pod check's expected address; CHANGELOG entry. Verified against the live Cilium configuration (`cluster-pool`, `10.0.0.0/8`).

## 2. Checks

- [x] 2.1 `cd ansible && ansible-lint`, `openspec validate kube-ovn-pod-cidr --strict`, and a scan of the diff for site data.

## Workflow follow-up

- After merge: resume the cloud-in-k8s rollout at step 2 (`kubeovn`).

# v1.19.8

## Changes by Kind

### Improvement

- Add Dependabot (GitHub Actions, pip, Terraform, Go test harness) and a lint workflow running shellcheck on every tracked shell script, with self-contained agent rules and skills

### Bug Fix

- Clear the terraform fmt and tflint findings of tf/libvirt and lint Terraform in CI

# v1.19.7

## Changes by Kind

### Bug Fix

- Raise the kubelet's pod limit to 250 on bare metal (k8s_max_pods, also applied to a running node and kubeadm's kubelet-config), and roll the Loki gateway out without a surge, which a single node could never schedule; on a running VM cluster the first replay writes the same 110 explicitly and restarts each kubelet once.

# v1.19.6

## Changes by Kind

### Bug Fix

- Give containers a yakir AppArmor profile (cri-o's default plus rules for its stacked label): on Ubuntu 26.04 the runtime stacks the profile on "unconfined", and cri-o's crio-default then denied signals between a container's own processes (PostgreSQL 18 hung at initdb)

# v1.19.5

## Changes by Kind

### Bug Fix

- Make the kubelet and cri-o require the local-path filesystem on bare metal, so a boot without it keeps the node down instead of creating volumes on the root filesystem

# v1.19.4

## Changes by Kind

### Bug Fix

- Drop Grafana's init-chown-data container: running as root with only CAP_CHOWN, it could not enter the directories Grafana creates on a local-path volume (no fsGroup relabelling), so on bare metal every restart after the first start failed in Init

# v1.19.3

## Changes by Kind

### Bug Fix

- Pin the cri-o, Helm and Kubernetes signing keys to their fingerprints and rebuild each keyring when upstream publishes a new copy (the Kubernetes key served at the time expired on 2026-12-28 and was never refreshed on deployed hosts); keep the Helm key out of /tmp and out of apt's legacy global keyring; install gnupg with the base packages

# v1.19.2

## Changes by Kind

### Bug Fix

- Run one Cilium operator replica on bare metal: the chart's two replicas cannot share a node, so the second stayed Pending and the Cilium readiness wait timed out

# v1.19.1

## Changes by Kind

### Bug Fix

- Add the cri-o and Helm signing keys without apt-key, which Ubuntu 26.04 no longer ships: the run stopped at the cri-o key on such a host

# v1.19.0

## Changes by Kind

### Improvement

- Add a third deployment path, deploy-to-baremetal: one all-in-one node on an existing, shared Ubuntu host, with the ingress address added beside the host's own, local-path as the default StorageClass instead of Rook, a schedulable control plane, kubelet reservations and host slice CPU weights, additive ufw rules, host-safe base and hardening profiles, GitLab's objects on the existing S3 server, CDI's local-path StorageProfile (ReadWriteOnce Filesystem, copy clones) with cloud-in-k8s, and --reserved-pod-range / --no-pod-range-check as on deploy-to-libvirt; the address and reserved-range checks of deploy-to-libvirt move to a shared deploy-lib.sh

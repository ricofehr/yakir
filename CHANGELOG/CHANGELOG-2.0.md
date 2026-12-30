# v2.0.2

## Changes by Kind

### Bug Fix

- Refresh the cri-o, Kubernetes and Helm apt keyrings before the first apt update, so a repository key whose expiry upstream extended no longer stops every replay at its first apt update
- Load br_netfilter at every boot and before any sysctl reload: after a reboot, replays failed at the first sysctl task on the net.bridge settings


# v2.0.1

## Changes by Kind

### Bug Fix

- Limit every pod to 4096 processes and threads (`k8s_pod_pids_limit`), so a fork bomb in a CI job pod cannot exhaust the node's process table


# v2.0.0

## Changes by Kind

### Improvement

- Release every merged feat or fix PR automatically: a vX.Y.Z tag on its merge commit (feat bumps the minor, fix the patch, type! the major), a GitHub release made of the notes it added to CHANGELOG/unreleased.md, and those notes moved into CHANGELOG-X.Y.md; a check refuses a feat or fix PR that adds no notes
- Breaking: bare metal is the only deployment path; the Vagrant (`./up`) and Terraform/libvirt (`./deploy-to-libvirt`) VM paths, their sizings, keepalived, Rook/Ceph and the VM-only hardening (grub, interface renaming, replaced sshd_config, wheel group, SHA-512 hashing) are removed; v1.24.0 is the last release with the VM paths
- Breaking: `deploy-to-baremetal --sizing` is gone; monitoring, log collection and tracing are always deployed
- The cluster's managers and workers come from the inventory groups, and the control plane's taint and Cilium's operator replicas follow the node count, ready for workers joining the bare-metal node
- SSH hardening stays a drop-in that sets no user, group, listen address or port restriction and leaves the host's SSH firewall rules alone, so existing key logins keep working


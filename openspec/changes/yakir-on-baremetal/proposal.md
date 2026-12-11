# Proposal

## Why

Both deployment paths build Kubernetes out of virtual machines. On a single KVM host the
8-VM `large` topology pays for eight guest kernels, eight copies of every per-node daemon,
a three-member etcd, a Ceph cluster and the RAM each guest pins whether it uses it or not.
A single all-in-one node installed directly on the Ubuntu host runs the same component set
with a fraction of that overhead, so yakir needs a third path that targets bare metal.

The target is a shared host: it already runs a web server on its main address, a host
firewall, containers and desktop workloads. The VM-oriented roles assume a disposable
machine (they rewrite grub and rename NICs, reboot, replace `sshd_config` and PAM, set the
hostname, bind `*:80/443`) and would break that host, so the new path must change none of
that.

## What Changes

- New `deploy-to-baremetal` script: no provisioning. It generates a one-host inventory
  named after the target's real hostname and runs the existing playbook with the same
  options as `deploy-to-libvirt` (CNI, domain, mirrors, cert issuer, backup, gitops,
  cloud-in-k8s and its NAT network, `--ansible-tags`). New flags: `--host-ip`, `--ingress-ip`, `--ingress-interface`,
  `--ingress-allow-cidrs`, `--local-path-dir` (default `/opt/k8s-pvs`), `--sizing`
  (default `large`). Addresses are validated before anything runs.
- New `baremetal` sizing: one node that is manager, leader and the only schedulable node,
  with the `large` component set by default (`medium`/`small` selectable).
- A secondary **ingress address** is added to a host interface without bouncing it, and
  serves as both the Kubernetes API endpoint and the HAProxy listen address. The host's
  main address stays with the services already on it. keepalived is not deployed.
- HAProxy can bind a single address (default stays `*` on the VM paths).
- New `local-path` storage plugin: the default StorageClass, backed by a host directory that
  must be a mountpoint. Rook-Ceph is not deployed on bare metal, and the monitoring,
  logging and tracing PVCs use `local-path`.
- Pods take addresses from `global_k8s_pod_cidr`, which the host firewall opens. CDI's
  StorageProfile on bare metal is local-path's (RWO Filesystem, copy clones) instead of
  Rook RBD's.
- The IPv4/CIDR and reserved-pod-range checks of `deploy-to-libvirt` move to a shared `deploy-lib.sh`, sourced by
  both scripts, with no behaviour change on the libvirt path.
- No `kubectl proxy` service on bare metal: on a shared host its unauthenticated
  cluster-admin endpoint would be open to every local process.
- The control-plane taint is not applied when the cluster has a single node.
- `base` can leave the host's identity and accounts alone (hostname, timezone, the login
  user's shell and password, sudoers, the global SSH client config). `linux_hardening` gets a `baremetal` profile: no
  grub, NIC rename or reboot; SSH hardening as a drop-in that keeps TCP
  forwarding; IPv6 stays on; loose reverse-path filtering.
- Host coexistence: when ufw is active, rules are added for pod traffic to the host and for
  the API and Git-SSH ports on the ingress address. The host's own slices get a higher CPU
  weight than the pods (the kubelet owns the pods' weight and sizes it from allocatable
  CPU, roughly 10x the systemd default on a large host), and the kubelet reserves memory and
  CPU for the host's services, which hard-caps the pods' cgroup as a group.
- PAM hardening applies a rule only when the host ships its module, on every path; the
  wheel restriction is not applied on bare metal (Ubuntu has no `wheel` group).
- GitLab object storage on an external S3 store: on bare metal the gitops role creates
  GitLab's buckets (name prefix, so they cannot collide with the off-site backup bucket on
  the same store) and a bucket-scoped user on the S3 server behind `--backup-server`, and
  stores the credentials in GitLab's namespace for the GitOps repository to consume.
- README: a bare-metal section and an operator runbook for moving off the libvirt cluster:
  export the secrets worth keeping, destroy the VMs, remove libvirt, remount the freed disk
  at the local-path directory, move the web server to its own address, deploy. The cluster
  is rebuilt from scratch (yakir + GitOps) instead of restored with Velero: no volume data
  has to be kept, and a restore would have to remap Rook StorageClasses that local-path
  cannot provide.

The VM paths keep their current behaviour (every new switch defaults to what they do today),
except that a PAM rule whose module the host lacks is no longer written: today those rules
break console `login` and `passwd` on Ubuntu 24.04+.

## Capabilities

### New Capabilities

- `baremetal-deployment`: installing yakir as a single all-in-one node on an existing
  Ubuntu host. It covers the deploy script's interface and checks, the ingress address,
  local-path storage, scheduling on the only node, host-safe hardening and coexistence
  with the host's own services.

- `host-hardening`: what the hardening role changes on a host, per profile (`vm`, `baremetal`):
  boot loader and interface naming, SSH, kernel parameters, and PAM rules gated on the
  host shipping their modules.

### Modified Capabilities

None. `deploy-tooling` describes `deploy-to-libvirt`, which this change leaves untouched.

## Impact

- Branch: `yakir-on-baremetal`
- New: `deploy-to-baremetal`, `ansible/sizing_vars/sizing_vars_baremetal.yml`, a
  `baremetal_host` role (preflight, ingress address, firewall), the local-path tasks in
  the `csi` role.
- Changed: `ansible/playbook.yml` (baremetal role, keepalived guard), `gitops` (external
  object store for GitLab, sharing the MinIO client setup with the off-site store), `group_vars/all/*`
  (`global_baremetal` and the values derived from it), `base`, `linux_hardening`, `k8s`
  (kubeadm taints, kubelet reservations), `virtualization` (local-path StorageProfile), `deploy-to-libvirt`
  (sources `deploy-lib.sh`), `baremetal_host` (host slice CPU weight), `haproxy` (bind address), `csi`,
  README, CLAUDE.md (third path).
- New external dependency: rancher `local-path-provisioner`, release manifest pinned in
  `group_vars/all/global`.
- Companion change in the GitOps repository (its own MR, private): use the cluster's
  default StorageClass instead of a pinned Rook one, and consume the external object-store
  credentials and bucket prefix instead of Rook bucket claims when told to. Until it lands, a
  `--gitops-repo` deploy on bare metal does not get a working GitLab.
- Follow-up, not in this change: removing the libvirt path.
- Rebased on the merged cloud-in-k8s prerequisites; `deploy-tooling`'s requirements are
  unchanged by the move of the checks into `deploy-lib.sh`.

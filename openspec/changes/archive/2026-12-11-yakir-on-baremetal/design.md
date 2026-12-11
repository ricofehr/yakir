# Design

## Context

See proposal.md (Why). Facts from the code that shape the approach:

- `playbook.yml` runs four plays. Only plays 2-4 load `sizing_vars.yml`, so play 1 (`base`,
  `linux_hardening`, `crio`) cannot see anything a sizing file defines. A bare-metal switch
  has to arrive as an extra var.
- The sizing files build `sizing_k8s_managers`/`sizing_k8s_nodes` by indexing the inventory
  groups. `sizing_vars_large.yml` indexes `managers[0..2]` and `nodes[0..4]` and fails on a
  one-host inventory.
- `global_cluster_sizing` gates monitoring (`!= small`), logcollect (`== large`) and
  tracing (`global_tracing_enabled`, `== large`).
- The control-plane endpoint is the name `control-plane`, which `/etc/hosts` maps to
  `global_controlplane_endpoint_ip`. kubeadm adds that IP to the API cert SANs, and `k8s`
  waits for the API on it.
- `k8s/prerequisites.yml` loads `br_netfilter` and sets `bridge-nf-call-iptables=1`. With
  libvirt removed (runbook), no guest is bridged on the host any more, so this stays as is.
- `linux_hardening/vars/main.yml` holds the sysctl list as a role constant. `grub2.yml`
  reboots when `net.ifnames=0` is not active. `pam.yml` references `pam_tally.so` and
  `pam_cracklib.so`, which Ubuntu 24.04+ no longer ships.
- The kubelet (`enforceNodeAllocatable: [pods]`, the default) owns the `kubepods` cgroup:
  it sets `memory.max` to capacity minus reserved, and the CPU weight from allocatable CPU
  (shares = millicores x 1024 / 1000, mapped onto cgroup v2 weight). With 24 allocatable
  cores that weight is around 900, against 100 for `system.slice` and `user.slice`. Any
  drop-in on `kubepods.slice` is overwritten at runtime.
- `gitops/tasks/gitlab.yml` already drives the S3 server behind `backup_s3_url` with the
  admin credentials file: it fetches a pinned `mc`, writes an admin alias, and creates the
  locked off-site bucket and a write-only user.
- `csi` dispatches on `csi_plugin` (`rook`). Nothing else currently ships a StorageClass.
- `global_k8s_pod_cidr` (`10.244.0.0/16`) is kubeadm's `podSubnet`, Calico's and Flannel's
  pool and, on a fresh install, Cilium's `cluster-pool`; a running Cilium keeps its pool.
  With `--cloud-in-k8s -c cilium` the `cni` role checks every node's range against
  `--reserved-pod-range`.
- The `virtualization` role sets CDI's StorageProfile of the default StorageClass to Rook
  RBD's entry (RWX Block first, `csi-clone`).
- The cloud-in-k8s prerequisites (`global_cloud_in_k8s_enabled`, roles `kube_ovn`, `multus`,
  `virtualization`) are node-count agnostic: Kube-OVN's central databases go on the
  managers, the NAT gateways' macvlan attaches to `multus_external_interface`, and the KVM
  check only needs one node offering `devices.kubevirt.io/kvm`. `deploy-to-libvirt`
  validates the NAT flags with ~70 lines of IPv4/CIDR helpers.

## Goals / Non-Goals

**Goals:**
- A single switch (`global_baremetal`) from which every bare-metal difference is derived in
  `group_vars`. Roles take explicit, overridable variables and never test the switch
  themselves.
- Unchanged rendering on the VM paths: every new variable defaults to today's behaviour.

**Non-Goals:**
- Multi-node bare metal (adding workers to the bare-metal node).
- Running the migration steps from Ansible: they are one-off and destructive, so they stay a
  runbook.

## Decisions

### 1. One switch, derived variables

`deploy-to-baremetal` passes `-e global_baremetal=true` (default `false` in
`group_vars/all/global`). `group_vars` maps it onto role variables:

| Variable | Default (VM) | Bare metal |
|---|---|---|
| `base_shared_host` | `false` | `true` |
| `linux_hardening_profile` | `vm` | `baremetal` |
| `haproxy_bind_address` | `*` | ingress IP |
| `csi_plugin` | `rook` | `local-path` |
| `global_storage_class` | `rook-ceph-block` | `local-path` |
| `k8s_controlplane_schedulable` | `false` | true when `global_k8s_nodes` is empty |
| `k8s_system_reserved` / `k8s_eviction_hard` | unset (kubelet defaults) | set |
| `baremetal_host_slice_cpu_weight` | n/a (role skipped) | `2000` |
| `gitops_gitlab_object_store` | `rook` | `external` |
| `k8s_kubeproxy_enabled` | `true` | `false` |
| `virtualization_storage_profile` | Rook RBD (RWX/RWO Block, `csi-clone`) | local-path (RWO Filesystem, `copy`) |
| keepalived play guard | runs | skipped |

*Alternative:* pass each value as its own `-e` from the script. That's rejected because
extra vars beat every scope, so the values could no longer be overridden in `group_vars`,
and the script would duplicate knowledge the stack should own. A `deployment_target`
string was rejected as well: a boolean is enough for two cases (rule of three).

The ingress IP takes the place of the VIP: the script passes it as
`global_controlplane_endpoint_ip`. It is the API endpoint, the cert SAN, the `/etc/hosts`
target of `control-plane`, and the HAProxy bind address.

### 2. `baremetal` sizing file

`sizing_vars_baremetal.yml` lists one manager (`managers[0]`), `sizing_k8s_nodes: []`,
`sizing_persistence_disk: true`, and `sizing_cluster_sizing: "{{ baremetal_sizing | default('large') }}"`.
The script's `--sizing` becomes `-e baremetal_sizing=…`, so the component gates keep their
current meaning. *Alternative:* parametrise `sizing_vars_large.yml` by group size. Rejected:
that would change the VM files for a case they don't have.

Inventory: one host in `[man01]`, with `[managers:children] man01`, `[leader:children] man01`
and an empty `[nodes]`. Play 3 then matches no host, which is a no-op. Host vars:
`ansible_host=<host-ip>`, `ansible_user` (flag `--ssh-user`, default `$USER`) and
`ansible_python_interpreter`.

### 3. Hostname

The script runs `ssh <user>@<host-ip> hostname -s` and uses the result as the inventory
name. The kubeadm node name and the `/etc/hosts` lines then already match the host, and
`base` skips `ansible.builtin.hostname` when `base_shared_host` is true. The same switch skips
the other tasks that rewrite a machine's identity or accounts, harmless on a disposable VM
and not on a shared host: the timezone, the global `ssh_config` lines that disable host-key
checking, and `user.yml` (it sets the login user's shell to bash, locks its password and
adds a passwordless sudo group). Locale, packages and swappiness still run.
*Alternative:* a `--node-name` flag. Rejected: a second source of truth that can disagree
with the host.

### 4. New role `baremetal_host` (play 1, before `crio`, `when: global_baremetal`)

Single reason to change: adapting a shared host to carry the node. It has four task files:

- `preflight.yml`
  - asserts that `ingress_interface` exists;
  - asserts that the local-path directory is a mountpoint (`findmnt --mountpoint`);
  - if the ingress IP is not configured locally, fails when `arping -D -c 2 -I <iface>`
    reports a duplicate;
  - fails when `ss -Htlnp` shows `0.0.0.0`/`*`/the ingress IP on 80/443/2222 held by
    anything other than `haproxy`.

  These checks run before any change.
- `network.yml`: writes `/etc/netplan/60-yakir-ingress.yaml` (mode `0600`), declaring
  `addresses: [<ip>/32]` on the interface under the same netplan type
  (`bridges`/`ethernets`, from `ansible_facts[iface].type`). netplan merges address lists
  across files. A change notifies `netplan generate`, so networkd gets the address at the
  next boot; the running link gets it from `ip addr add`, guarded by a read of its current
  addresses. Neither `netplan apply` (it can re-create a bridge and with it every attached
  port) nor `networkctl reload` (it reconfigures the link and can restart its DHCP client,
  dropping the host address for a moment) is used.
  *Alternative:* a `systemd-networkd` drop-in next to netplan's generated unit. Rejected:
  it depends on netplan's internal unit file name.
- `firewall.yml`: runs only when `ufw status` reports active. It uses `community.general.ufw`
  to: deny the pod CIDR as a source on the ingress interface (inserted first, against
  spoofing from the LAN); allow the pod CIDR (`10.244.0.0/16`, see §10) to the host's TCP
  ports in `baremetal_host_pod_ports` only (6443, 10250, 9100, 80, 443) and out through the
  host (routed, answers come back by conntrack); allow 80/443 to the ingress IP from
  anywhere; allow 6443/2222 to the ingress IP from each `ingress_allow_cidrs` entry. With
  cloud-in-k8s on, Kube-OVN's join network (`100.64.0.0/16`, through `ovn0`) is treated like
  the pod CIDR. The module is idempotent and only adds rules.
  The ingress NodePorts are bound to the loopback (`k8s_nodeport_addresses: [127.0.0.0/8]`,
  `haproxy_ip: 127.0.0.1`): on the host's addresses kube-proxy would DNAT them to Traefik in
  PREROUTING, past the ufw INPUT rules, and Git over SSH would be reachable from any network.

- `slices.yml`: writes `/etc/systemd/system/{system,user}.slice.d/50-yakir-cpu.conf` with
  `CPUWeight={{ baremetal_host_slice_cpu_weight }}`, then reloads systemd. Weight
  propagates at runtime, so nothing restarts. The default `2000` gives the host about 2:1
  over pods on a large host, without capping either.
  *Alternatives:* a `kubepods.slice` drop-in, rejected because the kubelet overwrites it; a
  `CPUQuota` on pods, rejected because it's a hard cap and wastes idle CPU, against the
  efficiency goal; a large `systemReserved` CPU, which only shrinks the weight linearly and
  also cuts schedulable capacity.

`ingress_interface`, `ingress_allow_cidrs` and `csi_local_path_dir` come in as extra vars
from the script.

### 5. HAProxy bind address

`haproxy.cfg.j2` changes from `bind *:80` to `bind {{ haproxy_bind_address }}:80` (same for
443/2222). The default is `*`, so the rendered file is byte-identical on the VM paths. The
backends stay `<node ip>:<nodeport>`.

### 6. local-path storage in `csi`

`csi/tasks/main.yml` gains `local_path.yml` when `csi_plugin == 'local-path'`. It applies the
rancher release manifest at a pinned version (`global_local_path_version`, latest stable at
implementation time). The manifest is fetched by `ansible.builtin.get_url` with a checksum,
then applied with `kubernetes.core.k8s` — no helm chart, because upstream publishes the
chart only inside its git repository. The `local-path-config` ConfigMap is overridden with
`nodePathMap` `DEFAULT_PATH_FOR_NON_LISTED_NODES -> [csi_local_path_dir]`, the
`local-path` StorageClass is annotated as default, and the task waits for the provisioner
Deployment to be Ready, with the terminal-pod field selector from CLAUDE.md.
`volumeBindingMode: WaitForFirstConsumer` stays as is.

### 7. Taint and kubelet

- `kubeadm.conf.j2` `InitConfiguration.nodeRegistration` gets `taints: []` when
  `k8s_controlplane_schedulable`. For re-runs and existing nodes, `kubeconfig.yml` (leader)
  runs `kubectl taint node <name> node-role.kubernetes.io/control-plane:NoSchedule-` when
  the taint is present, after reading it with `kubectl get node -o jsonpath`, so
  `changed_when` stays accurate.
- `KubeletConfiguration` renders `systemReserved` and `evictionHard` only when they're
  defined. Bare-metal defaults: `systemReserved: {cpu: "2", memory: 8Gi}` and
  `evictionHard` with all five kubelet signals (a set `evictionHard` replaces the defaults as a
  whole): `memory.available: 2Gi` and the defaults for the others, overridable. With the
  default `enforceNodeAllocatable: [pods]` this hard-caps the pods' memory as a group and
  limits nothing on the host. `system-reserved` enforcement (capping the host's own
  slices) is deliberately not enabled.
- `/etc/hosts` gets only the `control-plane` line on bare metal (`k8s_shared_host`): the
  VM path's rewrite of the `127.0.0.1` line and of the nodes' lines would drop the host's own
  aliases. `~/.kube/config` is backed up before the admin kubeconfig replaces it.
- The `kubeproxy` unit (`kubectl proxy` on `127.0.0.1:8001`, cluster-admin without
  authentication) is not installed on bare metal (`k8s_kubeproxy_enabled: false`): on a
  shared host every local process, host-network containers included, would reach it, and
  the fixed port may already be taken. The admin kubeconfig covers the same use.

### 8. Hardening profiles

`linux_hardening/tasks/main.yml`:
- includes `grub2.yml` only for profile `vm`;
- `pam.yml` runs on both profiles. Each rule becomes a data entry (file(s), block, module)
  in `vars/main.yml`. The role finds the module directory once (`find /usr/lib /lib -name
  pam_unix.so`, whose parent is the module dir) and writes a rule only when
  `<dir>/<module>` exists. Skipped rules are listed in one `debug` task. The `pam_wheel`
  entry is tagged `profiles: [vm]`. *Alternative:* compare `ansible_distribution_version`,
  rejected because module availability depends on packages (`libpam-cracklib`,
  `libpam-modules`), not only on the release. With today's modules on Ubuntu 24.04+, only
  `pam_wheel` and the `pam_unix` hashing rule survive on the VM path, which also fixes the
  broken console login there;
- `ssh.yml`: profile `vm` keeps today's full templates. Profile `baremetal` writes
  `/etc/ssh/sshd_config.d/10-yakir.conf` (PermitRootLogin no, PasswordAuthentication no,
  KbdInteractiveAuthentication no, PermitEmptyPasswords no, the Ciphers/MACs lists, LoginGraceTime 30,
  X11Forwarding no) and validates it with `sshd -t` before restarting;
- sysctl: the role-constant list moves into two vars (`linux_hardening_kernel_sysctl_common`
  + per-profile overrides). The bare-metal profile drops `net.ipv6.conf.all.disable_ipv6`
  and the IPv6 router-advertisement/autoconf/`max_addresses` overrides (the host may take
  its IPv6 address by SLAAC), keeps the kernel's `pid_max` (65536 is too low for a host
  running pods and thread-heavy applications: threads count against it), and sets
  `rp_filter` to `2`. Implemented as one ordered list whose entries may carry `profiles`,
  filtered by a `when`, so the VM run applies the same values in the same order.

Note that Ubuntu's `sshd_config` includes `sshd_config.d/*.conf` *first*, in name order, and
the first value wins. The drop-in is named `10-` so it comes before the files Ubuntu and
cloud-init ship (`50-cloud-init.conf`, `60-cloudimg-settings.conf`), which may enable password
authentication. A host file deliberately numbered below 10 still wins.

### 9. GitLab object storage on the external S3 store

`gitops_gitlab_object_store` (`rook` | `external`, from `global_baremetal`). For `external`,
`gitlab.yml` is split so both stores share one client setup:
- `minio_client.yml`: today's steps (controller check, read the admin credentials file,
  private temp dir, pinned `mc` by checksum, admin alias), included once when either the
  off-site store or the object store is set up. The cleanup stays in the caller's `always`.
- `offsite.yml`: today's off-site bucket, lock, lifecycle, writer user and Secret,
  unchanged.
- `object_store.yml`:
  - `mc mb --ignore-existing` for each name in `gitops_gitlab_object_buckets` (the eleven
    GitLab buckets) prefixed with `gitops_gitlab_object_bucket_prefix` (default `factory-`).
    The prefix keeps the in-cluster staging bucket for backups from landing on the locked
    off-site `gitlab-backups`. No object lock (GitLab deletes in its own buckets);
  - policy `gitlab-objects-rw` limited to `arn:aws:s3:::<prefix>gitlab-*` (rendered from a
    template, like `gitlab-backup-writer.json.j2`);
  - user `gitlab-objects`, with its secret reused from the cluster Secret when it exists,
    generated otherwise, and the same TAKEOVER warning as the off-site user;
  - Secret `gitlab-object-store` in `ai-gitlab`, keys `Endpoint`, `AccessKey`, `SecretKey`
    (the key names Rook's object-user Secret uses, so the GitOps side only swaps a Secret
    name and an endpoint), plus `BucketPrefix`.

The S3 endpoint is `backup_s3_url`, reached from pods through the host's web server. The pod
CIDR rule in §4 already admits that path.

That Secret is the contract with the GitOps repository: its name, keys and the bucket names
under the prefix. The companion MR there makes the class-pinned PVCs use the cluster
default and, behind a value, reads this Secret instead of creating Rook bucket claims.

### 10. Pods take addresses from the cluster's pod CIDR

A bare-metal cluster is always a fresh install, so every CNI plugin, Cilium included,
allocates from `global_k8s_pod_cidr`, and the ufw rules of §4 open that same variable
(`baremetal_host_pod_cidrs`). No CNI change is needed on bare metal. *Alternative:* open
Cilium's old `10.0.0.0/8` default pool in ufw. Rejected: it would also admit every other
`10.x` source on the network to the host.

CDI's StorageProfile follows the StorageClass: on bare metal `virtualization_storage_profile`
is local-path's (RWO Filesystem, clone strategy `copy`, crons as PVCs); Rook RBD's
block modes and `csi-clone` would make every disk import fail there.

### 11. cloud-in-k8s on bare metal

`deploy-to-baremetal` takes `--cloud-in-k8s` and the three NAT flags with the same meaning
and checks as `deploy-to-libvirt`. The NAT network must contain the host address and the
ingress address. The gateways attach through `--ingress-interface` (`multus_external_interface`).
`--reserved-pod-range` and `--no-pod-range-check` come along too, with the same check.
The IPv4/CIDR helpers, the NAT checks and the reserved-range check move to `deploy-lib.sh` at the repository root,
sourced by both scripts; `deploy-to-libvirt`'s behaviour and messages don't change.
*Alternative:* leave cloud-in-k8s out of bare metal. Rejected: a cluster migrated from the
VM path would lose a platform it runs.

### 12. Fresh deploy instead of restore

Decided with the user: there is no volume data to keep. A Velero restore would need a
StorageClass map that local-path cannot honour for CephFS and bucket claims, and it would
fight Argo CD. The runbook therefore covers only exporting hand-seeded Secret values that
outside clients depend on.

## Risks / Trade-offs

- [A single disk or striped array behind the local-path dir] → losing one disk loses every PV.
  The README says so, and Velero (when configured) is the backup.
- [GitOps repository not yet adapted] → its Rook bucket claims fail to sync without the Rook
  CRDs, and its pinned `rook-ceph-block` PVCs stay `Pending`. The companion MR lands before
  the first bare-metal `--gitops-repo` deploy; the README says so.
- [Single S3 server holds both GitLab's data and its off-site copies] → a server loss loses
  both. Accepted for a single-host deployment, and documented. The off-site bucket keeps its object lock.
- [Docker on the host sets the iptables `FORWARD` policy to `DROP`] → the CNI installs its
  own `FORWARD` accepts for the pod CIDR (flannel and Cilium both do). This is part of the
  post-deploy verification in the runbook.
- [A LAN machine routing the pod or service CIDR through the host] → it reaches pods
  directly, through the CNI's own FORWARD accepts, as it reaches pods on a VM node today.
  Not addressed here; NetworkPolicies are the defence.
- [A host not rendered by networkd] → preflight asserts that
  `netplan get renderer` is `networkd` (or unset, which defaults to networkd) and fails
  otherwise.
- [Root filesystem holds container images] → `crio` storage stays on `/var/lib/containers`;
  the kubelet `nodefs.available` eviction protects the host. Moving it is out of scope.
- [Kube-OVN on a shared host] → with cloud-in-k8s on, Kube-OVN loads Open vSwitch and adds
  `ovn0` and iptables rules on the host itself, not in a guest. Its removal follows the
  README's "Reverting" steps plus a reboot. Opt-in, like on the VM paths.
- [Single node] → no HA: upgrades and reboots take the whole cluster down. Accepted for an
  all-in-one node.

## Migration Plan

This is the operator runbook in the README, executed by hand:

1. Export the hand-seeded Secret values worth keeping (for example notification tokens used
   by outside clients) with `kubectl get secret -o yaml`, and store them outside the repo.
2. Destroy the VM cluster (`terraform destroy` in `tf/libvirt`),
   then purge the libvirt/QEMU packages.
3. Free the filesystem that held the VM images (libvirt's default `/var/lib/libvirt`):
   drop any mount dependency on it, unmount it, point its fstab entry at `/opt/k8s-pvs`,
   mount it there, empty it, and remove the old directory.
4. Move the host's web server listeners from `0.0.0.0` to the host address.
5. Run `deploy-to-baremetal`, fetch the admin kubeconfig, and re-seed the exported Secrets.
6. Verify: node `Ready` and untainted, default StorageClass `local-path`, PVCs bound under
   `/opt/k8s-pvs`, ingress answering on the ingress address, and the host's own services
   still up.

Rollback: there is no going back to the old cluster (destroyed in step 2). A failed bare-metal
run is reset with `kubeadm reset`, removing the netplan file and the drop-ins, and then
re-running.

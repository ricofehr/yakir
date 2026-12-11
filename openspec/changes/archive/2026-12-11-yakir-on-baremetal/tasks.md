# Tasks

Gates used below: `cd ansible && ansible-lint` (profile production, clean),
`shellcheck -x deploy-to-libvirt deploy-to-baremetal deploy-lib.sh`, and render checks with
`ansible-playbook --syntax-check` / `ansible -m template` against a throwaway inventory. No
playbook is run against a real host from this change.

## 1. Switch and sizing

- [x] 1.1 Add `global_baremetal: false` to `group_vars/all/global`, plus the derived values from design §1 (`global_storage_class`, `csi_plugin` in `group_vars/leader/csi`, `haproxy_bind_address` in `group_vars/managers/haproxy`, `base_shared_host`, `linux_hardening_profile`, `k8s_controlplane_schedulable`, kubelet reservations, `gitops_gitlab_object_store` in `group_vars/leader/gitops`). Verify that `ansible -i <vm-like inventory> -m debug` prints today's values with the switch off, and the bare-metal values with `-e global_baremetal=true`
- [x] 1.2 Create `ansible/sizing_vars/sizing_vars_baremetal.yml` (one manager, `sizing_k8s_nodes: []`, `sizing_cluster_sizing` from `baremetal_sizing`, default `large`). Verify with a one-host inventory that `global_cluster_sizing`, `global_tracing_enabled` and `global_k8s_nodes` resolve to `large`/`true`/`[]`, and to `small`/`false` with `-e baremetal_sizing=small`
- [x] 1.3 Guard the keepalived role in `playbook.yml` with `when: not global_baremetal | bool`. Verify by evaluating the guard with both switch values (`--list-tasks` lists a role's tasks whatever its `when`)

## 2. `baremetal_host` role

- [x] 2.1 Scaffold `roles/baremetal_host` (defaults: `baremetal_host_ingress_ip`, `_interface`, `_allow_cidrs`, `_local_path_dir`, pod CIDR; `meta/main.yml` like the other roles) and add it to play 1 before `crio`, with `when: global_baremetal | bool` and tags `core`, `baremetal`. Verify that ansible-lint is clean and its guard is true only with the switch on
- [x] 2.2 `preflight.yml`: interface exists; local-path dir is a mountpoint; netplan renderer is networkd; ingress IP not answering elsewhere (`arping -D`, skipped when the IP is already local); 80/443/2222 not held by a non-haproxy process on `*`/`0.0.0.0`/ingress IP. Each failure message names the value. Verify ansible-lint, and check each `failed_when` expression against sample `ss`/`findmnt`/`arping` outputs with `ansible -m debug`
- [x] 2.3 `network.yml`: template `/etc/netplan/60-yakir-ingress.yaml` (0600, `bridges` or `ethernets` from the interface facts, `<ip>/32`), a handler running `netplan generate` only, and the address added live with `ip addr add` when missing. Verify that the rendered YAML passes `python3 -c 'import yaml…'` for both interface types and that no task calls `netplan apply`
- [x] 2.4 `firewall.yml`: only when `ufw status` says active; deny the pod CIDR as a source on the ingress interface (inserted first), allow pod CIDR (plus Kube-OVN's join CIDR when `global_cloud_in_k8s_enabled`) to `baremetal_host_pod_ports` and routed out, 80/443 to the ingress IP from anywhere, 6443/2222 to the ingress IP from each allowed CIDR (`community.general.ufw`, already a pinned collection). Verify ansible-lint and that no task uses `state: reset` or a default-policy change
- [x] 2.5 `slices.yml`: `system.slice.d` and `user.slice.d` drop-ins with `CPUWeight={{ baremetal_host_slice_cpu_weight }}` (default 2000), plus a `daemon-reload` handler; no service restart. Verify ansible-lint and that the rendered drop-ins hold only `[Slice]` + `CPUWeight`

## 3. Host-safe roles

- [x] 3.1 `base`: when `base_shared_host` (default `false` in `roles/base/defaults/main.yml`), skip the hostname, the timezone, the two global `ssh_config` lines and `user.yml` (shell, password lock, admin group, sudoers). Verify with `ansible-lint` and a check-mode run of the role's task list (`--list-tasks`) that those tasks carry the guard and the locale/packages/swappiness tasks do not
- [x] 3.2 `linux_hardening`: add the `linux_hardening_profile` default `vm`; include `grub2.yml` for `vm` only; tag sysctl entries with `profiles` (bare metal: no `disable_ipv6`, no IPv6 RA/autoconf/`max_addresses` overrides, no `pid_max`, `rp_filter` 2). Verify that the VM profile's applied list equals today's list in order (debug diff) and that the bare-metal one lacks those entries
- [x] 3.3 `linux_hardening/ssh.yml`: for `baremetal`, write `sshd_config.d/10-yakir.conf` with `validate: sshd -t -f %s`-safe content (via a full-config check) and notify `Restart ssh`. Leave `/etc/ssh/sshd_config` and `ssh_config` untouched; `vm` keeps the current templates. Verify that the rendered drop-in contains no `AllowTcpForwarding`/`ListenAddress`/`AllowUsers`, and that ansible-lint is clean
- [x] 3.4 `linux_hardening/pam.yml`: rules as data (files, block, module, profiles) in `vars/main.yml`; locate the PAM module dir once; write a rule only when its module exists and its profiles include the current one (`pam_wheel`: `vm` only); one debug task lists the skipped rules. Verify ansible-lint, and with `ansible -m debug` over sample module lists that a 24.04-like host keeps only `pam_wheel` + `pam_unix` on `vm` and only `pam_unix` on `baremetal`

## 4. Kubernetes node

- [x] 4.1 `kubeadm.conf.j2`: `taints: []` under `nodeRegistration` when `k8s_controlplane_schedulable`; `systemReserved`/`evictionHard` in `KubeletConfiguration` when defined. Verify by rendering with both switch values: the VM rendering is byte-identical to the current template output
- [x] 4.2 Idempotent taint removal on the leader when `k8s_controlplane_schedulable` (read the taint, then remove it with `changed_when` tied to its presence). Verify ansible-lint and the jsonpath expression against a sample `kubectl get node -o json`

- [x] 4.3 Pod addresses: no CNI change (main pins every plugin, Cilium on a fresh install, to `global_k8s_pod_cidr`); `baremetal_host_pod_cidrs` derives from `global_k8s_pod_cidr`. Verify the `cni` role and `group_vars/leader/cni` have no diff against `origin/main`

- [x] 4.4 `k8s`: `k8s_kubeproxy_enabled` (default `true`, `false` from `global_baremetal` in `group_vars/all/k8s`) guards the kubeproxy import. Verify ansible-lint and the guard's value under both switch values

## 5. HAProxy and storage

- [x] 5.1 `haproxy.cfg.j2`: `bind {{ haproxy_bind_address }}:<port>` for 80/443/2222; default `*` in role defaults. Verify that the VM rendering is byte-identical to today's and the bare-metal one binds the ingress IP
- [x] 5.2 Pin `global_local_path_version` (latest stable rancher/local-path-provisioner release, checked at implementation time) with the manifest checksum; add `csi_local_path_*` defaults
- [x] 5.3 `csi/tasks/local_path.yml`: fetch the manifest with checksum, apply it, override `local-path-config` `nodePathMap` with the configured directory, mark `local-path` default, and wait for the provisioner Deployment to be Ready (terminal-pod field selector). Hook it in `csi/tasks/main.yml` on `csi_plugin == 'local-path'`. Verify ansible-lint, and that the rendered ConfigMap JSON parses
- [x] 5.4 Check that monitoring/logcollect/tracing take `global_storage_class` (via their group_vars) and do not hard-code `rook-ceph-block`. Verify with `grep -rn rook-ceph ansible/roles ansible/group_vars` that the only hits are in `csi` rook files

## 6. GitLab object storage on the external S3 store

- [x] 6.1 Split `gitops/tasks/gitlab.yml`: `minio_client.yml` (controller check, credentials read, temp dir, pinned `mc`, admin alias), `offsite.yml` (today's steps, unchanged), with the cleanup kept in `always`. Verify by diffing task names and the MinIO shell step against `origin/main`: same off-site steps, with only the credentials read split (admin keys in `minio_client.yml`, passphrase in `offsite.yml`) and the user-secret file renamed; ansible-lint clean
- [x] 6.2 `object_store.yml` + `gitlab-objects-rw.json.j2`: prefixed buckets (`gitops_gitlab_object_buckets`, `gitops_gitlab_object_bucket_prefix: factory-`), scoped policy, user `gitlab-objects` with its secret reused from the cluster Secret, TAKEOVER warning, Secret `gitlab-object-store` (`Endpoint`, `AccessKey`, `SecretKey`, `BucketPrefix`, `no_log`). Run only when `gitops_gitlab_object_store == 'external'` and `backup_s3_url` + the admin credentials file are set. Verify that the rendered policy JSON parses, only names `<prefix>gitlab-*` resources and never `gitlab-backups` without the prefix; ansible-lint clean
- [x] 6.3 Document the variables and the Secret contract in `gitops/defaults/main.yml` comments and in the README's bare-metal section. Verify that the README names the Secret, its keys and the prefix

## 7. Deploy script

- [x] 7.0 Move `ip_to_int`, the CIDR membership helper and the NAT external-network checks from `deploy-to-libvirt` into `deploy-lib.sh` (sourced relative to the script's directory); `deploy-to-libvirt` keeps its flags, messages and exit paths. Verify `shellcheck -x`, and run `deploy-to-libvirt` with a refusing `terraform` stub first in `PATH` and each bad NAT value: same messages as `origin/main`'s script, and a valid NAT set still reaches the stub
- [x] 7.1 Create `deploy-to-baremetal` from `deploy-to-libvirt`'s option parsing (same shared flags), minus terraform/VM flags, plus `--host-ip`, `--ingress-ip`, `--ingress-interface`, `--ingress-allow-cidrs`, `--local-path-dir`, `--sizing`, `--ssh-user`, plus `--cloud-in-k8s` and the NAT flags; RFC 5737 defaults; `-h` lists them. Verify that `shellcheck -x deploy-to-baremetal` is clean and `-h` shows the defaults from the spec
- [x] 7.2 Validation: IPv4 for both addresses, ingress != host, CIDR syntax for each allowed network, sizing in small|medium|large, `--gitops-repo` requires `--backup-server` and `--minio-admin-credentials-file`, NAT checks via `deploy-lib.sh` with the host and ingress addresses in the NAT network, all before any SSH or playbook call. Verify by running the script with each bad value: it exits non-zero with the value named, and with `--ansible-path /bin/false` and refusing `ssh`/`python3` stubs nothing past validation runs
- [x] 7.3 Read the hostname over SSH, write the one-host inventory, symlink `sizing_vars_baremetal.yml`, install collections, and call the playbook with `-e global_baremetal=true` and the address/dir/sizing vars (array-quoted like `deploy-to-libvirt`). Verify with `--ansible-path echo` and `ssh`/`python3`/`pip3`/`ansible-galaxy` stubs that the printed command line and generated inventory match the design, and that `ansible-inventory -i <generated> --graph` shows the host in managers and leader with an empty nodes group

## 8. Documentation

- [x] 8.1 README: add the bare-metal path to the intro, the repository tree (`deploy-to-baremetal`, `baremetal_host`), and a "Bare-metal deployment" section with prerequisites (Ubuntu, netplan/networkd, a dedicated mount for local-path, a second address, existing web servers bound to the host address), options, an example with RFC 5737 values, single-disk caveat, the S3 store holding both GitLab data and off-site copies, the GitOps-repository companion change that must land first, and the migration runbook from design.md. Verify that every flag in `deploy-to-baremetal -h` appears in the README and that the diff contains no private address or host name
- [x] 8.2 CLAUDE.md: name the third path in "What this is", add `shellcheck deploy-to-baremetal` to Commands, and add `deploy-to-baremetal` to the "never run" rule. Verify by reading the section back

## 9. Integration checks

- [x] 9.1 Run the full gates: `cd ansible && ansible-lint`, `shellcheck -x deploy-to-libvirt deploy-to-baremetal deploy-lib.sh`, `tflint --chdir=tf/libvirt`, `ansible-playbook --syntax-check` with a VM inventory and with the generated bare-metal inventory. All clean, except tflint's warnings on `tf/libvirt`, which this change does not touch and `origin/main` already has
- [x] 9.2 VM-path regression: render `haproxy.cfg`, `kubeadm.conf`, the Cilium values, the sysctl list and the off-site task list with the libvirt inventory and the large sizing; compare with renders from `origin/main`. They are identical (the PAM rule set differs only by the skipped missing-module rules)

## 10. Review fixes

- [x] 10.1 NodePorts on the loopback on bare metal (`k8s_nodeport_addresses` → `KubeProxyConfiguration.nodePortAddresses`, `haproxy_ip: 127.0.0.1`); drop the routed rule to the pod CIDR. Verify the VM `kubeadm.conf` and `haproxy.cfg` renders stay identical to `origin/main`, and the bare-metal ones carry `127.0.0.0/8` and `127.0.0.1`
- [x] 10.2 `k8s_shared_host` gates the `/etc/hosts` rewrites (only `control-plane` added) and `~/.kube/config` is backed up; PAM blocks carry `YAKIR` markers, the default-marker cleanup runs on `vm` only, password hashing (`pam_unix`, `login.defs`) is `vm` only; the sshd drop-in is checked with `sshd -T` and removed on failure; uppercase hostnames and a trailing slash on `--local-path-dir` are handled in the script. Verify ansible-lint, shellcheck and the dry runs

## 11. Rebase on the pinned pod pool and the CDI StorageProfile

- [x] 11.1 `virtualization`: `virtualization_rbd_storage_profile` (the previous default, unchanged) and `virtualization_local_path_storage_profile` (RWO Filesystem, `copy`, `pvc`) in role defaults; `group_vars/leader/virtualization` picks one from `global_baremetal`. Verify with `ansible -m debug` that the VM value equals `origin/main`'s and the bare-metal one is the local-path profile
- [x] 11.2 `deploy-lib.sh`: `check_reserved_pod_range`, moved from `deploy-to-libvirt`; `deploy-to-baremetal` takes `--reserved-pod-range` / `--no-pod-range-check` and forwards them like `deploy-to-libvirt`. Verify shellcheck, and that the function and `origin/main`'s inline block give the same output and exit code over the flag combinations
- [x] 11.3 `baremetal_host` sets `--local-path-dir` to `root:root 0700`: the provisioner's `setup` script creates each volume directory 0777. Verify ansible-lint

## Workflow follow-up

- After merge, CI archives the change (`openspec-archive.yml`).
- The operator runs the README runbook on the target host; the first real deploy is the end-to-end test.
- Companion MR in the GitOps repository (default StorageClass, external object store reading `gitlab-object-store`); it must merge before the first bare-metal `--gitops-repo` deploy.

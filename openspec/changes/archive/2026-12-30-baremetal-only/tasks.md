## 1. Baseline for the "no change" proof

- [x] 1.1 Before any edit, render offline the variable set of the bare-metal inventory, with documentation addresses and the live wrapper's flags but no secrets: `kubeadm.conf.j2`, `kubeadm-join.conf.j2`, `haproxy.cfg.j2`, the list of hardening sysctls and PAM rules that apply, the Helm `set_values`/values dicts of `monitoring`, `logcollect`, `tracing`, `ingress`, `gitops`, `cni` (Cilium) and `virtualization`, and the topology variables (`global_k8s_managers`, `global_k8s_nodes`, `global_man01_*`, `k8s_controlplane_schedulable`, `cni_cilium_operator_replicas`). Save them to the scratchpad as the reference. Also save `sshd -T` and `ufw status numbered` (SSH rules) read from the live host, read-only.

## 2. Remove the VM paths and their tooling

- [x] 2.1 Delete `up`, `vagrantfiles/`, `deploy-to-libvirt`, `tf/`, `.tflint.hcl`, `ansible/inventories/` and `plans/`
- [x] 2.2 `.github/workflows/lint.yml`: shellcheck `-x deploy-to-baremetal deploy-lib.sh .claude/scripts/base-ref`; drop the `up` line and the Terraform/TFLint steps
- [x] 2.3 `.github/dependabot.yml`: drop the terraform entry and its comment
- [x] 2.4 `.gitignore`: drop the Vagrant, `ansible/inventory`, `ansible/tfinventory`, `ansible/sizing_vars.yml` and Terraform entries (keep `ansible/baremetalinventory`)
- [x] 2.5 `.claude/settings.json`: drop the `terraform`, `./up`, `./deploy-to-libvirt` and `vagrant` rules, keep `./deploy-to-baremetal` denied
- [x] 2.6 `.claude/hooks/{lint,verify,stop-lint-reminder}.sh`: lint `deploy-to-baremetal` (and `deploy-lib.sh`) instead of `up` / `deploy-to-libvirt`; drop the Terraform branches and messages
- [x] 2.7 `.agents/skills/post-impl-check/SKILL.md`: drop the Terraform row and lines, name the shellcheck targets above
- [x] 2.8 Delete `terraform-ic` in `.claude/agents/`, `.opencode/agents/` and `.agents/agents/`

## 3. Topology and sizings

- [x] 3.1 Add `ansible/group_vars/all/topology`: `global_k8s_managers` / `global_k8s_nodes` as lists of `{name, ip}` built from the `managers` / `nodes` groups (`ansible_host`). Move `global_man01_*` there if needed. Remove `global_persistence_disk`, `global_cluster_sizing` and the `sizing_*` aliases from `group_vars/all/global`
- [x] 3.2 Delete `ansible/sizing_vars/` and the three `vars_files: sizing_vars.yml` in `playbook.yml`. Drop `**/sizing_vars/**` from `.ansible-lint`'s kinds
- [x] 3.3 `playbook.yml`: `baremetal_host` and `monitoring`/`logcollect`/`tracing` without `when:`. Remove the `keepalived` entry
- [x] 3.4 Remove `global_tracing_enabled` and the `gitops`, `ingress`, `logcollect` and `monitoring` `*_tracing_enabled` group_vars and role defaults. Make their tracing branches unconditional in the tasks
- [x] 3.5 Inline `monitoring_persistence_disk` / `logcollect_persistence_disk` as YAML `true` where they reach Helm. Remove the unused `cert_manager_persistence_disk`
- [x] 3.6 `deploy-to-baremetal`: remove `--sizing` (help, parsing, validation, the `--gpu`/`small` check), the `sizing_vars.yml` symlink and `-e baremetal_sizing` / `-e global_baremetal=true`. Keep the generated inventory unchanged

## 4. Collapse `global_baremetal`

- [x] 4.1 Remove `global_baremetal` from `group_vars/all/global`
- [x] 4.2 `base`: delete `tasks/user.yml` and the timezone, hostname and two ssh_config tasks guarded by `base_shared_host`. Remove `base_shared_host`, `base_timezone`, `base_layout` and `base_firstboot_creates_path` from defaults and group_vars
- [x] 4.3 `linux_hardening`: remove `linux_hardening_profile`. Delete `tasks/grub2.yml`, the `Update grub` handler and the `grub_default`, `ssh_config` and `sshd_config` templates. Keep the baremetal SSH drop-in unconditional. In `vars/main.yml`, drop the `[vm]`-only entries and every `profiles` key, keeping the `baremetal` values (`rp_filter: 2`, cracklib, tally). Drop the `selectattr('profiles', …)` filters and the default-marker cleanup in `pam.yml`, and the `login.defs` SHA512 task that is vm-only
- [x] 4.3a Keep `sshd_dropin.conf.j2` byte-identical and its task's validate/assert/rescue unchanged. The hardening sets no `AllowUsers`/`AllowGroups`/`ListenAddress`/`Port`/`AuthorizedKeysFile`/`Match`, and no role touches the SSH port's ufw rules: `git grep` proves it
- [x] 4.4 `k8s`:
  - set role defaults `k8s_max_pods: 250`, `k8s_system_reserved: {cpu: '2', memory: '8Gi'}`, `k8s_eviction_hard` (the five signals), `k8s_nodeport_addresses: ['127.0.0.0/8']`, and drop the group_vars ternaries;
  - group_vars `k8s_controlplane_schedulable: "{{ global_k8s_nodes | length == 0 }}"`;
  - delete `kubeproxy.yml`, its import and tag, and `k8s_kubeproxy_enabled`;
  - keep only the control-plane line in `local_hosts_file.yml` and remove `k8s_shared_host`
- [x] 4.5 `cni`: group_vars `cni_cilium_operator_replicas` is `1` when `managers + nodes` is a single host, `2` otherwise. Reword the `--reserved-pod-range` comment in defaults
- [x] 4.6 `csi`: remove `csi_plugin` and import `local_path.yml` only. Delete `rook.yml`, the four Rook templates, the Rook defaults and group_vars (`csi_rook_*`, `csi_k8s_nodes`, `csi_ceph_version`) and `global_rook_version` / `global_ceph_version`
- [x] 4.7 Storage classes: `global_storage_class: local-path`. Change the `monitoring`, `logcollect`, `tracing` and `virtualization` role defaults to `local-path`. Set `virtualization_storage_profile` to today's local-path profile, byte for byte, and delete the RBD and local-path profile variables and the group_vars ternary. Reword the Rook comment in `monitoring/tasks/main.yml`
- [x] 4.8 `haproxy`: default `haproxy_ip: 127.0.0.1`, group_vars `haproxy_bind_address: "{{ global_controlplane_endpoint_ip }}"`, drop `haproxy_eth`
- [x] 4.9 Delete `roles/keepalived/` and `group_vars/managers/keepalived`. Reword the keepalived comment in `gitops/tasks/main.yml`
- [x] 4.10 `git grep -nE 'global_baremetal|sizing|keepalived|rook|ceph|libvirt|vagrant|terraform|tracing_enabled|_profile\b' -- ansible` returns nothing outside intended names (Loki's `object_store`, `vm.*` sysctls)
- [x] 4.11 Only the first manager holds the ingress address: `baremetal_host_ingress_holder` (group_vars: `inventory_hostname == global_man01_hostname`) gates `network.yml`, the ingress preflight block and the two ingress ufw rules, and `haproxy` runs on the first manager only. Keep `.gitignore` entries for files pre-v2.0.0 checkouts leave behind

## 5. Prove "no change" offline

- [x] 5.1 Re-render everything from 1.1 and compare it with the reference. Every file and dict must be identical. A difference that is intended has to be documented in design.md first, or fixed
- [x] 5.2 `cd ansible && ansible-lint` is clean (profile production). `ansible-playbook --syntax-check` on the playbook with the generated-style bare-metal inventory passes
- [x] 5.3 shellcheck of `deploy-to-baremetal`, `deploy-lib.sh`, `.claude/scripts/base-ref`, the hooks and every tracked `*.sh` is clean. `.github/scripts/release-test.sh` passes. actionlint is clean on the workflows
- [x] 5.4 `deploy-to-baremetal --sizing large` and `-h` behave as specified: unknown option; no sizing in the help. Check this by running the script's argument parsing only (it exits before Ansible)

## 6. Docs and specs

- [x] 6.1 README:
  - delete "Vagrant deployment", "Ansible install"'s VM text, "Run"/"Options" for `up`, "Kvm deployment" and "Moving off a libvirt cluster";
  - rewrite the intro, tree and component table;
  - remove the sizing, keepalived and Rook mentions and the examples that use `./up` or `./deploy-to-libvirt`;
  - update the Development table (no Terraform)
- [x] 6.2 `CLAUDE.md` and `AGENTS.md` (and `docs/agents/*` if they mention them): one deployment path, commands without terraform/tflint/`up`, CI description, layout, playbook order without keepalived and sizing guards, never-commit/never-run lists, style table, specialist agents without `terraform-ic`
- [x] 6.3 Update the `## Purpose` paragraphs of `openspec/specs/deploy-tooling` and `openspec/specs/host-hardening`, which deltas cannot change, so they no longer describe libvirt or a `vm` profile
- [x] 6.4 `CHANGELOG/unreleased.md`: Improvement bullets for the removal (VM paths, sizings, keepalived, Rook; monitoring/logcollect/tracing always on; topology from the inventory) and a note that `v1.24.0` is the last release with the VM paths
- [x] 6.5 Scan the diff and the change folder for home paths, RFC 1918 addresses beyond the existing documentation examples, and key prefixes
- [x] 6.6 `openspec validate baremetal-only --strict` passes

## 7. Live check (after merge, with the owner's go)

- [x] 7.1 On the bare-metal host: fast-forward the yakir checkout to the merge, then run the full `deploy-yakir` replay. Expect `failed=0` and no changed task except those already known to change on every replay (Velero CLI and kube-bench extraction). Argo CD apps stay Synced/Healthy, and `helm list` revisions are unchanged. `sshd -T` and the SSH ufw rules are identical to the 1.1 reference, and the sshd drop-in task reports no change
  - Done in steps: two runs first stopped before changing anything, on an expired repository key and on `br_netfilter` missing after a reboot (both fixed by `replay-blockers`), and one on hardware virtualisation turned off in the firmware (re-enabled). The remaining roles then ran with `--ansible-tags gpu,bench,gitops` and `--ansible-tags virtualization`: `failed=0`, only the Velero CLI / kube-bench extraction changed, Helm revisions, `sshd -T`, the drop-in and the SSH ufw rules unchanged, Argo CD apps Synced/Healthy
- [x] 7.2 After the replay, key login to the host still works as the host user from each of the operator's machines and from the VPN network (checked from one machine by the agent, the others by the owner)
  - Publickey login checked by the agent from one machine; the owner confirmed the others

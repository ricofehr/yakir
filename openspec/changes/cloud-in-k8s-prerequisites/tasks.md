# Tasks

Every Ansible check below runs from `ansible/` (`cd ansible && ansible-lint`), as `CLAUDE.md`
requires. No task applies anything to a cluster.

## 1. The switch and Cilium's shared CNI directory

- [x] 1.1 Add `global_cloud_in_k8s_enabled: false` to `ansible/group_vars/all/global`, with a comment in the style of the tracing switch; verify `ansible-lint` stays clean.
- [x] 1.2 Add `cni_cilium_exclusive: true` to `ansible/roles/cni/defaults/main.yml` and map it to `{{ not (global_cloud_in_k8s_enabled | bool) }}` in `ansible/group_vars/leader/cni`; verify with `ansible -m debug` (or a one-off template render) that it yields `true` by default and `false` with `-e global_cloud_in_k8s_enabled=true` passed as a string.
- [x] 1.3 In `ansible/roles/cni/tasks/cilium.yml`: read `cni-exclusive` from the `cilium-config` ConfigMap before the Helm task (tolerating its absence), add `cni.exclusive` to the release values, and after it restart and wait for the `cilium` daemonset only when the stored value differed. Task names written for an operator. Verify `ansible-lint` is clean and, by reading the conditions, that a replay and a first install both skip the restart.
- [x] 1.4 Add the README paragraph on the shared CNI directory (what the switch changes for Cilium, the one-off agent restart, the flag being permanent once set); verify it carries no site-specific name or address.

## 2. Role `kube_ovn`

- [x] 2.1 Create `ansible/roles/kube_ovn/{defaults,vars,tasks}`: Helm repository URL and chart name in `vars/`, version, namespace, pod and join CIDRs and manager list in `defaults/`; add `global_kube_ovn_version: "v1.17.2"` to the global file and `ansible/group_vars/leader/kube_ovn` mapping version and `global_k8s_managers`. Verify `ansible-lint` is clean.
- [x] 2.2 Tasks: label each manager `kube-ovn/role=master` (`kubernetes.core.k8s`, `state: patched`), add the repository, deploy release `kube-ovn` from `kube-ovn-v2` with `cni.nonPrimaryCNI=true` and `cni.configPriority="90"`, letting Helm wait for the release to be ready (as the platform's CI does, and as no pod exists to select before the release is in). Verify with `helm template` of the pinned chart and those values that the agent and controller carry `--non-primary-cni-mode=true`, and that `ansible-lint` is clean.
- [x] 2.3 Have the ConfigMap `ovn-vpc-nat-gw-config` in `kube-system` carry `enable-vpc-nat-gw: "true"` (superseded by 8.7: the chart renders it); verify it matches the one in the cloud-in-k8s CI at `a8310cb`.
- [x] 2.4 Add the role to `ansible/playbook.yml` (leader play, after the platform roles and before `bench`, tags `cluster` and `kubeovn`, `when: global_cloud_in_k8s_enabled | bool`); verify `ansible-playbook --list-tasks --tags kubeovn` against a sizing inventory lists only this role's tasks.
- [x] 2.5 README: Kube-OVN row in the components table and its part of the new section (non-primary mode, where central runs and what it asks of the managers, the two CIDRs it reserves and how to move them); verify versions match the variables.

## 3. Role `multus` and the external network

- [x] 3.1 Create `ansible/roles/multus/{defaults,vars,tasks}`: version in the global file (`global_multus_version: "v4.3.2"`) mapped in `ansible/group_vars/leader/multus`; manifest URL, its SHA-256 (computed from the file at the tag, in a fresh empty directory) and the memory limit in `vars/`. Verify the recorded checksum by downloading the file a second time.
- [x] 3.2 Tasks: fetch the manifest with the checksum, replace the image tag and the memory limit, assert both replacements are in the result, apply it, wait for `kube-multus-ds` to roll out. Verify by rendering the transformed manifest locally that it names `multus-cni:v4.3.2-thick` and `512Mi` and contains no `snapshot-thick`, and that `ansible-lint` is clean.
- [x] 3.3 `tasks/external_network.yml`: defaults `multus_external_cidr`, `multus_external_gateway`, `multus_external_exclude_ips`, `multus_external_interface` (all empty); assert gateway and interface when a CIDR is set; create the macvlan attachment and the Subnet only then. Verify by rendering with documentation-range values (`192.0.2.0/24`) that both definitions match CI's shape, and with no value that nothing is rendered.
- [x] 3.4 Add the role to `ansible/playbook.yml` after `kube_ovn` (tags `cluster`, `multus`, same `when`); verify `--list-tasks --tags multus` lists only this role's tasks.
- [x] 3.5 README: Multus row, what fronting every pod means, the external network (what each value is, that every address not excluded is handed out, the hypervisor bridge requirement) with RFC 5737 examples only; verify with `grep` that no non-documentation IPv4 address was added.

## 4. Role `virtualization`

- [x] 4.1 Create `ansible/roles/virtualization/{defaults,vars,tasks}`: `global_cdi_version: "v1.67.0"` and `global_kubevirt_version: "v1.10.0"` in the global file, mapped in `ansible/group_vars/leader/virtualization`; the four URLs and SHA-256 checksums in `vars/`, copied from the `instances` job at `a8310cb`. Verify each checksum by downloading the asset into a fresh empty directory.
- [x] 4.2 Tasks for CDI: fetch both manifests with checksums, apply the operator, wait for the `cdis.cdi.kubevirt.io` CRD to be Established, apply the CR, wait for `cdi` Available. Verify `ansible-lint` is clean and every `kubectl wait` on pods, if any, carries the terminal-phase field selector.
- [x] 4.3 Tasks for KubeVirt: fetch both manifests with checksums, server-side apply the operator, wait for the `kubevirts.kubevirt.io` CRD, apply the CR with `DeclarativeHotplugVolumes` merged into it, wait for `kubevirt` Available, then fail with a clear message when no node reports allocatable `devices.kubevirt.io/kvm`. Verify by rendering the merged CR that it lists the gate, keeps every upstream field and has no `useEmulation`.
- [x] 4.4 Add the role to `ansible/playbook.yml` after `multus` (tags `cluster`, `virtualization`, same `when`); verify `--list-tasks --tags virtualization` lists only this role's tasks.
- [x] 4.5 README: CDI and KubeVirt rows, the hardware virtualisation requirement and the absence of VolumeSnapshot support; verify versions match the variables.

## 5. AppProject destination

- [x] 5.1 In `ansible/roles/gitops/defaults/main.yml` add `gitops_cloud_in_k8s_enabled: false` and `gitops_cloud_in_k8s_namespace: "cloud-in-k8s"`, append the namespace to `gitops_project_namespaces` when enabled, and map the switch in `ansible/group_vars/leader/gitops`. Verify by rendering `app-project.yml.j2` both ways: the diff is exactly one destination and one Namespace whitelist entry.
- [x] 5.2 README, "What the root project is allowed to do": the conditional destination, why no cluster kind was added, and that `cloud-<project>` namespaces are outside Argo CD; verify against the rendered project.

## 6. `deploy-to-libvirt`

- [x] 6.1 Add `--cloud-in-k8s`, `--nat-external-cidr`, `--nat-external-gateway`, `--nat-external-exclude-ips`: declarations, help text, parsing, a `CLOUD_PARAMS` array passed to `ansible-playbook` (switch, the three values, and `VM_ETH` as the interface). Verify `shellcheck up deploy-to-libvirt` is clean.
- [x] 6.2 Validate before terraform: CIDR and gateway together, none of the three without the switch, IPv4 CIDR / address / `first..last` shapes. Verify each refusal, and the parameters a valid combination produces, on a copy of the script cut before its terraform step, so that nothing can be provisioned.
- [x] 6.3 README: the four flags in the KVM deployment options and an example with RFC 5737 addresses; verify the example matches the help text.

## 7. Rollout note and integration checks

- [x] 7.1 README section "Applying the cloud-in-k8s prerequisites to a live cluster": the five tagged steps with the check after each, and the revert of each, as in `design.md` — after confirming Kube-OVN's node cleanup and Multus' configuration cleanup against upstream documentation for the pinned versions. Verify every command is written for a generic cluster (placeholders, no site data).
- [x] 7.2 Add the `CHANGELOG` entry in the file's existing format; verify it names the switch and the four components with their versions.
- [x] 7.3 Run `cd ansible && ansible-lint`, `shellcheck up deploy-to-libvirt` and `tflint --chdir=tf/libvirt`; ansible-lint and shellcheck clean, tflint unchanged from `main` (its warnings are all in the untouched `tf/libvirt`).
- [x] 7.4 Run `openspec validate cloud-in-k8s-prerequisites --strict`; valid.
- [x] 7.5 Scan the diff and this change folder for site data (private LAN or VPN prefixes, user home paths, host names, key prefixes); no hit outside RFC 5737 ranges and the CIDRs upstream charts default to.

## 8. Review fixes

- [x] 8.1 Cilium restart: compare the wanted ownership with a record on the agents' pod template instead of the ConfigMap, so a run cut short still restarts them; verified by evaluating the condition for a first install, a cluster that never shared, a first opt-in, a replay and a switch back.
- [x] 8.2 Refuse an exclusive Cilium while the Multus daemon is deployed; verified by `ansible-lint` and by reading the two `when` conditions (skipped with the switch on).
- [x] 8.3 Multus namespace isolation, asserted like the image tag; verified by rendering the daemon configuration from the transformed manifest.
- [x] 8.4 Create the `cloud-in-k8s` namespace at Pod Security `baseline` in the gitops role when the switch is on; verified by `ansible-lint`.
- [x] 8.5 Check `--nat-external-exclude-ips` as a whole, so nothing after a newline reaches the playbook; verified with a value carrying a newline and extra variables.
- [x] 8.6 Move the external-network completeness check to the start of the `multus` role, require all four values or none and name the empty ones; verified by evaluating it with none, one, two and all four values.
- [x] 8.7 Kube-OVN: install from the chart archive pinned by SHA-256 (verified against the Helm index digest), pass the manager label to the chart, enable NAT gateways through the chart value in place of a ConfigMap of the role's own (verified in the chart's `templates/nat-gw/vpc-nat-config.yaml`), and wait for its pods on every run with the terminal-phase field selector.
- [x] 8.8 `deploy-to-libvirt`: require the three `--nat-external-*` flags together, check octets, prefix, gateway and excluded ranges numerically, and refuse a CIDR that does not contain the control-plane and node addresses; verified on the copy cut before terraform, one case per refusal plus two accepted ones.
- [x] 8.9 AppProject: add the cloud-in-k8s repository as a second source when the switch is on (`gitops_project_source_repos`, template loop); verified by rendering the project both ways.

## 9. Cloud NAT compatibility

- [x] 9.1 Multus: add namespace isolation only when no external network is configured, and assert the daemon configuration either way; verified by `ansible-lint` and by reading the two branches of the condition.
- [x] 9.2 multus: add the `cloud-in-k8s-networks` ValidatingAdmissionPolicy and binding (`templates/networks-policy.yml.j2`), applied before Multus, with an allowlist for the networks annotation and `default-network` refused; verified by rendering it and evaluating it with cel-go on 27 pods, including the JSON case/escape, `ns /name` and bare-`default-network` bypasses found in review: 0 mismatches, no runtime error.
- [x] 9.5 multus: also refuse Kube-OVN's `logical_switch`, `ip_address`, `mac_address` and `ip_pool` annotations outside the platform (`multus_kube_ovn_guarded_annotations`); verified by the harness below.
- [x] 9.6 Commit the off-cluster check (`ansible/roles/multus/tests/networks-policy/`: `cases.yaml`, `render.yml`, `check.go`, `run.sh`); verified by `run.sh` (31 cases, 0 failures), `shellcheck`, `gofmt`, `go vet` and `ansible-lint`.
- [x] 9.4 multus: record the isolation setting on the daemonset's pod template, so a change rolls the daemons; verified by rendering the transformed manifest with and without an external network.
- [x] 9.3 README: the conditional isolation, the policy, its rollout check and its revert; CHANGELOG entries. Verified against the rendered policy.

## Workflow follow-up

- After the pull request is merged, and not before: roll out on the live cluster step by step as in `design.md` (Migration Plan), with the checks between steps. The networks policy has only been evaluated off-cluster: its server-side dry runs belong to the `gitops` step.
- The platform's chart is then deployed from the ai-factory repository, in its own change.
- Archive this change once the pull request is merged.

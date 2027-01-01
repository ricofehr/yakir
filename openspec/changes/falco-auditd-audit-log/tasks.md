# Tasks

## 1. Host audit (auditd)

- [x] 1.1 Create `ansible/roles/host_audit/{defaults,tasks,handlers,templates}`. The defaults are:
  - `host_audit_max_log_file: 100` and `host_audit_num_logs: 10`;
  - the four `*_action` values (design §8);
  - `host_audit_privileged_tools`: sudo, su, passwd, chsh, newgrp, mount, umount, crontab, as absolute paths.

  Verify: ansible-lint is clean.
- [x] 1.2 Write the tasks:
  - install `auditd`; enable and start the service;
  - fail with a clear message when another process holds the audit netlink socket and auditd is not the owner (design Risks);
  - `stat` each privileged tool;
  - template `50-yakir.rules.j2` (0640): watches with the keys `identity`, `sudoers`, `sshd`, `kube-config`, `kubelet`, `cron`, `systemd` and `audit-config`; b64 and b32 `privileged-exec` rules with `auid>=1000 auid!=unset euid=0`; one `privileged-tool` rule per existing tool, both limited to human login sessions; no `-D`, no `-e`; a header comment saying the file is yakir's;
  - after flushing the handlers, `auditctl -l` checked for every yakir key;
  - `lineinfile` on `/etc/audit/auditd.conf` for each key.

  Handlers: `augenrules --load` when the rules change, and `systemctl kill --signal=SIGHUP auditd` when the configuration changes. Verify: ansible-lint is clean; render the template with a scratch playbook and check the output with `auditctl`-style lint (each line parses as `-w … -p wa -k …` or `-a always,exit …`); no `-e` line is rendered.
- [x] 1.3 In `ansible/playbook.yml`, add `role: host_audit`, tags `["core", "auditd"]`, after `linux_hardening`, with a one-line comment. Verify: `ansible-playbook --syntax-check` in a scratch copy with a sample inventory.
- [x] 1.4 Add a README section, "Audit and runtime security", with its auditd part:
  - what is recorded and under which keys;
  - `ausearch -k <key>` examples;
  - rotation;
  - the host's own rules are kept and nothing is locked;
  - how to revert.

  Add `host_audit` to the Components list. Verify: no site data appears in the section.

## 2. API server audit

- [x] 2.1 `ansible/roles/k8s/templates/audit-policy.yaml.j2` (the rule order of design §6) and `audit-webhook.yaml.j2` (a kubeconfig whose server is `http://127.0.0.1:{{ k8s_audit_webhook_port }}/k8s-audit`). New k8s defaults:
  - `k8s_audit_dir: /etc/kubernetes/audit` and `k8s_audit_log_dir: /var/log/kubernetes/audit`;
  - `k8s_audit_log_maxage: 30`, `k8s_audit_log_maxbackup: 10`, `k8s_audit_log_maxsize: 100`;
  - `k8s_audit_webhook_port: 9765`;
  - `k8s_audit_extra_args` and `k8s_audit_extra_volumes`, built once from these values and used by both the template and the live path.

  Verify: render both files with a scratch playbook; `python3 -c 'import yaml'` loads them; the policy lists the secrets/configmaps rule before the RBAC rule, and both before the catch-all Metadata rule.
- [x] 2.2 `ansible/roles/k8s/tasks/audit_files.yml`, run on managers before `kubeadm.yml`: the two directories (0700) and the two files (0600), the policy and webhook changes registered. In `kubeadm.conf.j2`, add `apiServer.extraArgs` and `extraVolumes` from the shared variables. Verify: render `kubeadm.conf.j2` with a scratch playbook; the result passes `kubeadm config validate --config` (run in the scratchpad with a downloaded kubeadm of the pinned minor version).
- [x] 2.3 `ansible/roles/k8s/tasks/apiserver_audit.yml` (design §7), included from `main.yml` on managers after `kubeconfig.yml`, tagged `apiserver-audit`:
  - patch `kubeadm-config` once, on the first manager, merging the audit settings into the stored ClusterConfiguration; idempotent;
  - `slurp` the live manifest and compute which audit flags or volumes are missing;
  - when one is missing: back up the manifest outside `manifests/`, render `yakir-apiserver.conf` (this manager's InitConfiguration plus the stored ClusterConfiguration), and run `kubeadm init phase control-plane apiserver --config`;
  - otherwise, when the policy or webhook file changed: `crictl stop` the kube-apiserver container;
  - finally, wait on `/readyz` (`uri` against `127.0.0.1`, `until`, `retries`), with a `fail_msg` naming the backup.

  Verify:
  - ansible-lint is clean;
  - the missing-flag expression, checked with `ansible localhost -m debug` against a sample manifest with and without the flags, gives the right list;
  - the ConfigMap merge, checked on a sample ClusterConfiguration, gives the same text when run twice.
- [x] 2.4 Check kube-bench runs CIS 1.12 (the `becnh_cis_version` typo was fixed on main by #127). Download the kube-bench 0.15.0 release into the scratchpad and check that `cfg/cis-1.12` exists. If it does not, set `global_bench_cis_version` to the newest `cfg/cis-*` it ships, and say so in the release note. Verify: list `cfg/` from the archive; that version's `master.yaml` names the four audit-log checks.
- [x] 2.5 Add the API audit part to the README section:
  - the policy levels, and why secrets stay at Metadata;
  - the log location and retention;
  - the webhook to Falco, and that it never blocks;
  - the live replay, one manager at a time, with the restart to expect;
  - how to revert (the manifest backup, the `kubeadm-config` keys).

  Verify: the tag names match `playbook.yml` and the task files.

## 3. Falco

- [x] 3.1 Resolve the pins in the scratchpad:
  - the latest stable `falcosecurity/falco` chart, with the archive's sha256;
  - the digests of the falco and falcosidekick images that chart uses, for amd64 (`crane digest` or `skopeo inspect`);
  - the `k8saudit` and `json` plugin tarballs from the Falco plugin download site, with their sha256s, checking that the plugin versions are compatible with that Falco version.

  Record them in `ansible/roles/falco/vars/main.yml`, with a comment that they are bumped together. Add `global_falco_version` to `group_vars/all/global`. Verify: `helm template` of the archive with the role's values renders every image with `@sha256:`.
- [x] 3.2 Create `ansible/roles/falco/{defaults,vars,tasks,templates}` and `group_vars/leader/falco`. The defaults are:
  - `falco_namespace: kube-falco`;
  - `falco_no_egress_namespaces: []` and `falco_trusted_namespaces` (design §4);
  - `falco_write_exception_images: []` and `falco_exec_exception_users: []`;
  - `falco_outbound_log_enabled: true`;
  - `falco_private_cidrs`;
  - `falco_node_addresses`, built from the inventory's managers and nodes;
  - `falco_sidekick_expire_after: 600`;
  - the Alertmanager URL.

  Verify: ansible-lint is clean.
- [x] 3.3 `templates/falco_rules.yaml.j2`, with the syscall rules of design §4: the shell override to WARNING, the two outbound rules, the node-address rule, and the two write rules. Also `templates/k8saudit_rules.yaml.j2`, with `required_plugin_versions` and the exec/attach (Warning) and port-forward (Notice) rules. Verify: run `falco --validate` on both rendered files in the pinned Falco image (`docker`/`container run` in the scratchpad); both are valid; with `falco_outbound_log_enabled: false` the Notice rule is rendered `enabled: false`.
- [x] 3.4 Write `tasks/main.yml`:
  - the namespace at Pod Security `privileged`;
  - the chart archive fetched to `~/.falco` with its checksum;
  - the plugin tarballs fetched to each manager (delegated, checksum) and unpacked to `/usr/share/yakir/falco-plugins/`;
  - Helm release `falco`: `driver.kind: modern_ebpf`, `leastPrivileged`, falcoctl off, `customRules`, a control-plane toleration, `json_output`, Falcosidekick with the Alertmanager output (design §5), web UI off;
  - DaemonSet `falco-k8saudit` (role template, same pinned image; the chart cannot set `hostNetwork` or unset `HOST_ROOT`): control-plane node selector and toleration, `hostNetwork`, no driver, the k8saudit and json plugins at the loopback `open_params`, the plugin hostPath mounted read-only, its rules in a ConfigMap whose checksum rolls the pods, and `http_output` to the Falcosidekick Service;
  - a `kubectl wait` on each release's pods, with the terminal-pod field selector.

  Verify: ansible-lint is clean; `helm template` of the release and the rendered DaemonSet (scratchpad) show no falcoctl container, the syscall DaemonSet's capabilities instead of `privileged`, and the hostPath mounted read-only.
- [x] 3.5 In `ansible/playbook.yml`, add `role: falco`, tags `["cluster", "falco"]`, after `tracing`, with a one-line comment (it needs Alertmanager and the log pipeline). Verify: `ansible-playbook --syntax-check` in the scratch copy.
- [x] 3.6 Add the Falco part to the README section:
  - the release and the k8saudit DaemonSet;
  - the rules, with their priorities and tunables;
  - what reaches ntfy and what only reaches Loki;
  - pinning, and how to bump;
  - Loki query examples;
  - how to revert.

  Add `falco` to the Components list. Verify: the variable names match the role defaults.

## 4. Log shipping

- [x] 4.1 In `ansible/roles/logcollect/tasks/main.yml`, add to the Fluent Bit values:
  - a toleration for `node-role.kubernetes.io/control-plane:NoSchedule`;
  - the two `tail` inputs (design §9), each with its own DB file;
  - two `loki` outputs, labelled `job=kube-audit` and `job=auditd`, plus `node`.

  Verify: ansible-lint is clean; `helm template` of the pinned fluent-bit chart (scratchpad) shows the toleration and the inputs; run `fluent-bit --dry-run -c` on the rendered config in the chart's image; it parses.
- [x] 4.2 Add to the README's log section the two new `job` labels and their example queries. Verify: the label names match the outputs.

## 5. Release notes, checks and the live cluster

- [x] 5.1 Add bullets under `### Improvement` in `CHANGELOG/unreleased.md` (Falco, auditd, API audit, the shipping) and under `### Bug Fix` (kube-bench ran the wrong CIS version). Verify: `.github/scripts/release-test.sh` passes.
- [x] 5.2 Run all of the following:
  - `cd ansible && ansible-lint`;
  - `shellcheck -x deploy-to-baremetal deploy-lib.sh`;
  - `tests/deploy-lib-test.sh`;
  - `python3 -m unittest discover -s tests`;
  - `openspec validate falco-auditd-audit-log --strict`.

  All must be clean. Scan the diff and this change folder for site data (host names, private prefixes outside the RFC 1918 *ranges* the rules need, home paths, key prefixes): no hit.
- [ ] 5.3 After merge (owner), on the live cluster, the replay of design's Migration Plan, tags in order:
  - `auditd`: `auditctl -s` shows `enabled 1`; `ausearch -k sudoers` returns an event after touching a sudoers.d file;
  - `apiserver-audit`: each kube-apiserver restarted once; `kubeadm-config` holds the flags; a replay gives `changed=0` and the same kube-apiserver container id;
  - `logcollect,falco`: Falco pods report `modern_ebpf`; the decision §3 outcome (the driver loads least-privileged, AppArmor unconfined) is recorded;
  - `bench`: the audit-log checks are `[PASS]`.
- [ ] 5.4 After merge (owner), check the behavior:
  - `kubectl exec -it` into a test pod gives a Warning alert in Alertmanager and a ntfy message;
  - `{job="kube-audit"}` shows that exec, and a `get secret` shows no `responseObject`;
  - `{job="auditd"}` shows the touch, and `sudo true --dummy-flag` leaves its `SYSCALL` record in Loki but no line with `dummy-flag` (the host log has it);
  - a pod in a test namespace added to `falco_no_egress_namespaces` that curls a public address raises a Warning;
  - a pod probing the k8saudit port on the node's address is refused (design Risks; add the firewall deny if it is not).

  Delete the test objects afterwards.
- [ ] 5.5 After merge (owner), watch for 24 hours:
  - Alertmanager's Falco alerts and Loki's ingestion rate against the Loki limits;
  - fill `falco_write_exception_images`, `falco_exec_exception_users` and `falco_trusted_namespaces` with what turned out legitimate (a follow-up PR);
  - a replay of `falco` reports `changed=0` with the pods unchanged.

## Workflow follow-up

- The archive workflow archives this change once every box above is ticked.
- If ntfy's resolved messages for Falco alerts prove noisy, follow up with a monitoring change: a Falco route without `send_resolved`.

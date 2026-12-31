# Design

## Context

- **kubeadm**: `roles/k8s/templates/kubeadm.conf.j2` sets only `certSANs` under `apiServer`.
  `kubeadm init` and `join` are guarded by state files, and `kubeadm.conf` is templated with
  `force: false`. So a template change alone never reaches a running cluster.
  `kubelet_limits.yml` is the precedent for a live path: change the node, then the kubeadm
  ConfigMap, so that `kubeadm upgrade` keeps the change.
- **logcollect**: Fluent Bit tails only `/var/log/containers` and the kubelet journal. It has no
  tolerations, so on a multi-node cluster it skips tainted managers. The chart already mounts the
  host's `/var/log`. Container stdout (Falco's JSON) already reaches Loki with `job=fluentbit`.
- **monitoring**: Alertmanager (`prometheus-alertmanager` in `kube-monitoring`, port 9093)
  routes `severity=~"warning|critical|fatal"` to `nextsre` (continue) and then to `ntfy`. No
  NetworkPolicy guards Alertmanager.
- **Pinning pattern** (`roles/gpu/vars/main.yml`): the chart archive is downloaded with a pinned
  sha256, images are pinned as `tag@sha256:…`, and the leader keeps the archive between runs.
- **bench**: kube-bench 0.15.0 runs `global_bench_cis_version` (1.12) since #127 fixed the
  misspelt `bench_cis_version`.
- **Hosts are shared**: the yakir CLAUDE.md and the `host-hardening` spec require that the
  host's own configuration is kept and the owner never locked out.

## Goals / Non-Goals

**Goals:**
- One replay brings auditd, API audit and Falco to a running cluster, with no change on the
  second replay.
- No secret value is ever written to a log by the new paths.
- Nothing new on the API request path can block it.

**Non-Goals:**
- Falco response actions (killing pods, Talon). Alerts only.
- The stock k8saudit ruleset: most of its rules need RequestResponse bodies, which this policy
  does not record. Only yakir's exec / attach / port-forward rules are loaded.
- Shipping auditd events through audisp plugins, or to anywhere but Loki.
- Grafana dashboards for Falco and audit. Loki Explore is enough for now.
- Encrypting the loopback webhook.

## Decisions

### 1. Falco from one pinned chart archive, plus a k8saudit DaemonSet

- **`falco`** is a DaemonSet on every node. It runs the `modern_ebpf` driver and the syscall
  rules, and bundles Falcosidekick.
- **`falco-k8saudit`** is a DaemonSet on control-plane nodes only (node selector
  `node-role.kubernetes.io/control-plane`, matching toleration). It uses host networking and has
  no driver (`engine.kind: nodriver`, no `config.d`, `HOST_ROOT` unset). It runs the `k8saudit`
  and `json` plugins with `open_params: http://127.0.0.1:9765/k8s-audit`, as uid 65534 with a
  read-only root filesystem and no capabilities. The role templates it itself, with the same
  digest-pinned Falco image: the chart has no `hostNetwork` setting, and it hard-codes
  `HOST_ROOT=/host`, which an `extra.env` entry cannot override without colliding on the `env`
  merge key. A checksum of its ConfigMap in the pod template rolls the pods when the
  configuration changes, and only then.

Both live in `kube-falco` at Pod Security `privileged`. The chart archive is fetched once to the
leader with a pinned sha256, as the gpu role does.

- **Why two**: the syscall DaemonSet must not share the host's network namespace, while the
  audit listener must sit on the manager's loopback, so the kube-apiserver can reach it without
  a ClusterIP, DNS or kube-proxy. Splitting also keeps a syscall-driver failure from stopping
  the audit feed.
- **Alternative**: a single Falco with both sources and a Service as the webhook target. The
  apiserver runs on host networking and its kubeconfig cannot resolve cluster DNS, so it would
  need a hard-coded ClusterIP. It would also put the webhook path through the CNI. Rejected.

### 2. No runtime fetching: falcoctl off, plugins from pinned tarballs

- `falcoctl.artifact.install` and `follow` are disabled in the release; the k8saudit DaemonSet
  has no falcoctl at all.
- **Syscall rules**: the stock `falco_rules.yaml` shipped inside the digest-pinned Falco image,
  plus yakir's rules from the chart's `customRules` (a ConfigMap rendered from the role's
  template).
- **Plugins**: the `k8saudit` and `json` plugin tarballs are downloaded from the official Falco
  plugin download site. The leader delegates this to each manager, with pinned sha256s, into
  `/usr/share/yakir/falco-plugins/`. That directory is mounted read-only into the
  `falco-k8saudit` pod.
- **Alternative**: falcoctl installing OCI artifacts pinned by digest. It relies on falcoctl's
  reference syntax and pulls from the registry at every pod start. The tarballs give the same
  pin with a sha256 the role checks itself.

### 3. Least-privileged syscall driver

The chart's `driver.modernEbpf.leastPrivileged: true` gives the capabilities `BPF`, `PERFMON`,
`SYS_RESOURCE` and `SYS_PTRACE` instead of `privileged: true`.

With `leastPrivileged` the chart also annotates the Falco container AppArmor `unconfined`
(allowed in a privileged namespace), so the host's stacked `yakir-container` profile from the
crio role cannot refuse its `bpf()` calls. It still does not become a privileged container. The
live check records that the driver loads this way.

### 4. yakir's rules (template `falco_rules.yaml.j2`)

- **Shell**: the stock `Terminal shell in container` rule (it already requires a TTY), with its
  priority raised to WARNING through a rule override. An interactive `kubectl exec -it … sh` also
  fires the k8saudit exec rule, so it gives two alerts. Accepted: they say different things (who
  did it versus what ran).
- **Outbound** (`yakir_outbound_connection`): a `connect` from a container to an address outside
  `falco_private_cidrs` (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`,
  `127.0.0.0/8`, `169.254.0.0/16`). It is written as two rules so each has a fixed priority:
  - Notice for any public destination; the rule is disabled when `falco_outbound_log_enabled` is
    false;
  - Warning when `k8s.ns.name` is in `falco_no_egress_namespaces`.

  A third rule, `yakir_connection_to_node`, raises Warning when the destination is in
  `falco_node_addresses` (built from the inventory's managers and nodes, plus the ingress address
  on the first manager) or in
  `169.254.0.0/16`, and the namespace is not in `falco_trusted_namespaces`. Default trusted
  namespaces: `kube-system`, `kube-cilium`, `kube-monitoring`, `kube-logcollect`,
  `kube-tracing`, `kube-falco`, `kube-amd-gpu`, `kubevirt`, `cdi`.
- **Writes**: `yakir_write_below_etc` and `yakir_write_below_binary_dir` fire on an open for
  writing (`open`, `openat`, `openat2`, `creat`) inside a container; a third rule fires on a
  `rename`, `link` or `symlink` whose target is in one of those directories (a file moved into
  place is never opened there). They are excepted for images matching
  `falco_write_exception_images` (default empty, filled during the live check).
- **k8saudit**:
  - `yakir_pod_exec_or_attach` (Warning): `ka.target.subresource in (exec, attach)`, output with
    `ka.user.name`, namespace, pod, `ka.uri.param[command]`;
  - `yakir_pod_portforward` (Notice);
  - `yakir_exec_through_node_proxy` (Warning): exec, attach (`ResponseStarted`) or run
    (`ResponseComplete`) through `nodes/proxy`, which reaches the kubelet past the pod API;
  - `yakir_refused_exec` (Notice): an exec, attach or port-forward the API server refused, which
    never reaches `ResponseStarted`;
  - all excepted for `falco_exec_exception_users`.

  These rules work at Metadata level: the subresource and command come from the request URI.
  The source address comes from the `json` plugin (`json.value[/sourceIPs/0]`): k8saudit
  0.18.0's `ka.sourceips` reads `requestObject.rules.sourceIPs`, which real events never have.

yakir's syscall rules require `k8s.ns.name exists`: on a shared host, a container its own
Docker runs has neither a namespace nor an image the container plugin can name, so it could
not be excepted. It is left to the stock rules.

All tunables are role defaults in `roles/falco/defaults/main.yml`. Environment-shaped values go
in `group_vars/leader/falco`.

### 5. Alerts through Falcosidekick, logs through Fluent Bit

Falco writes JSON to stdout. The existing Fluent Bit pipeline ships it to Loki (no Falcosidekick
Loki output, so there are not two copies).

Falcosidekick's Alertmanager output is configured as follows:
- `hostport` is the in-cluster Alertmanager Service, `endpoint` `/api/v2/alerts` (Alertmanager
  0.27 removed the v1 API that is Falcosidekick's default);
- `minimumpriority: warning`;
- `customseveritymap` maps Warning and Error to `warning`, and Critical, Alert and Emergency to
  `critical`;
- `expireafter` is set so each alert has an end time.

The existing routes then send it to NextSRE and ntfy. Monitoring is untouched.

The k8saudit DaemonSet points at the same Falcosidekick Service (`falco-falcosidekick`). Its web UI
stays disabled.

### 6. API audit: files on each manager, flags in kubeadm

The k8s role writes on each manager, before init or join:
- `/etc/kubernetes/audit/policy.yaml` (0600);
- `/etc/kubernetes/audit/webhook.yaml` (0600, a kubeconfig whose server is
  `http://127.0.0.1:9765/k8s-audit`);
- the directory `/var/log/kubernetes/audit/` (0700).

The `ClusterConfiguration` in `kubeadm.conf.j2` gains `apiServer.extraArgs`:
- `audit-policy-file`, `audit-log-path`, `audit-log-maxage: "30"`, `audit-log-maxbackup: "10"`,
  `audit-log-maxsize: "100"`, `audit-log-format: json`;
- `audit-webhook-config-file`, `audit-webhook-mode: batch`;
- `audit-webhook-initial-backoff`, left at its default.

It also gains `extraVolumes`: the audit config directory read-only, and the log directory
read-write. Joining managers read the cluster configuration from `kubeadm-config`, so they get
the flags too.

**Policy order** (first match wins):
1. `omitStages: [RequestReceived]`, globally.
2. None for these non-resource URLs: `/healthz*`, `/livez*`, `/readyz*`, `/version`, `/metrics`,
   `/openapi*`.
3. None for `get`, `list` and `watch` by `system:kube-scheduler`,
   `system:kube-controller-manager`, `system:apiserver`, `system:kube-proxy`, and the group
   `system:nodes`.
4. None for `coordination.k8s.io/leases` and for `events` (core and `events.k8s.io`).
5. Metadata for `secrets`, `configmaps`, `serviceaccounts/token` and
   `authentication.k8s.io/tokenreviews`.
6. RequestResponse for `rbac.authorization.k8s.io`, verbs `create`, `update`, `patch` and
   `delete`.
7. Metadata for everything else.

Exec, attach and port-forward fall to Metadata, which carries the command in `requestURI`.

### 7. Live control plane: kubeadm phase, one manager at a time

On a running cluster the play is already `serial: 1` over managers. The new
`apiserver_audit.yml` (tag `apiserver-audit`, also under `controlplane`) does the following:

1. Writes the policy and webhook files, keeping the previous policy beside it (`backup`).
2. Patches `kubeadm-config`: it merges the audit `extraArgs` and `extraVolumes` into the stored
   `ClusterConfiguration`. This runs once, on the first manager, and is idempotent.
3. Reads the live manifest `/etc/kubernetes/manifests/kube-apiserver.yaml`. If it is missing an
   expected audit flag or volume:
   - copies the manifest to `/etc/kubernetes/kube-apiserver.yaml.bak-yakir`, outside the
     manifests directory, where kubelet would run it;
   - renders `/etc/kubernetes/yakir-apiserver.conf`: an `InitConfiguration` with this manager's
     `localAPIEndpoint` and node name, plus the `ClusterConfiguration` just stored in
     `kubeadm-config`;
   - runs `kubeadm init phase control-plane apiserver --config` on that file, then removes it.
4. If step 3 did not run, the manifest existed before this run, and the checksum of the policy
   and webhook files differs from `/etc/kubernetes/audit/loaded.sha256`, stops the running
   kube-apiserver container with `crictl stop --timeout 30`. kubelet restarts it, and it
   rereads the files. The stamp, not "the files changed in this run", decides: a run that wrote
   new files and failed before this step still restarts it on the next replay.
5. Waits for a new container, then until `https://127.0.0.1:<port>/readyz` answers `ok`, before
   the play moves to the next manager. If either does not happen, the run stops with the backup
   to restore (the manifest after step 3, the previous policy after step 4).
6. Writes the checksum of the files the running kube-apiserver loaded to the stamp.

- **Why the kubeadm phase and not a YAML edit of the manifest**: the phase renders the manifest
  exactly as a later `kubeadm upgrade` would from `kubeadm-config`. Upgrades stay predictable
  and cannot silently drop the audit flags.
- **Alternative**: move the manifest out and back in to force a restart. That is what kubeadm
  upgrade does internally, but stopping the container is simpler and leaves the file alone.

### 8. auditd: a host role of its own

`host_audit` runs in play 1 after `linux_hardening`, with tags `core` and `auditd`.

- Installs the `auditd` package and enables the service.
- Templates `/etc/audit/rules.d/50-yakir.rules`. It has no `-D` and no `-e`; the package's
  `audit.rules` keeps the flush and buffer settings (augenrules puts them first).
- Runs `augenrules --load` only from a handler when the file changed, flushed at once, then checks
  with `auditctl -l` that every yakir key is loaded.
- Sets keys in `/etc/audit/auditd.conf` with `lineinfile`:
  - `max_log_file = 100` and `num_logs = 10`;
  - `max_log_file_action = ROTATE`;
  - `space_left_action = SYSLOG`, `admin_space_left_action = SUSPEND`;
  - `disk_full_action = SUSPEND`, `disk_error_action = SYSLOG`.
- Reloads auditd's configuration from a handler with `SIGHUP`, through
  `systemctl kill --signal=SIGHUP auditd`: systemd refuses a manual stop or restart of auditd.
- Rules: watches (`-p wa`) on the paths listed in the `host-audit` spec, each with its own key:
  `identity`, `sudoers`, `sshd`, `kube-config`, `kubelet`, `cron`, `systemd`, `audit-config`.
  Execve rules for `b64` and `b32`:
  - `-F euid=0 -F auid>=1000 -F auid!=unset -k privileged-exec`;
  - one `-F path=<tool> -F perm=x` line per tool in `host_audit_privileged_tools`, with the same
    login-uid filter (the kubelet runs `mount` for every volume), keyed `privileged-tool`.

  Tools missing on a host are skipped, because auditctl rejects a path that does not exist.

### 9. Log shipping (logcollect)

Fluent Bit gains a toleration for `node-role.kubernetes.io/control-plane:NoSchedule` and two
`tail` inputs, each with its own DB file:

- `/var/log/kubernetes/audit/audit.log`: parser `json`, tag `kubeaudit.*`, `Buffer_Max_Size 1MB`
  (RBAC bodies are long), output labels `job=kube-audit, node=${NODE_NAME}`;
- `/var/log/audit/audit.log`: raw lines, tag `auditd.*`, output labels
  `job=auditd, node=${NODE_NAME}`.
  A `grep` filter drops the `EXECVE`, `PROCTITLE`, `USER_CMD` (sudo), `TTY` and `USER_TTY`
  records first: they hold every argument
  of a root command, deploy secrets passed as flags among them. Loki keeps the `SYSCALL`
  record (binary, `auid`, key); the full trail stays in the host's log.

Labels stay low-cardinality: user, verb and resource are fields to query, not labels. The
`logcollect` tag must run after `host_audit` and `apiserver-audit`. It does in a full run; on a
live cluster the documented replay gives the tags in that order.

### 10. bench

#127 (on main) renamed `becnh_cis_version` to `bench_cis_version`, so kube-bench runs CIS 1.12.
kube-bench 0.15.0 ships `cfg/cis-1.12`, whose checks 1.2.17-1.2.20 the audit flags satisfy.

## Risks / Trade-offs

- **Loki volume grows**. The heavy sources are API audit at Metadata, privileged execs during
  Ansible runs (each deploy runs thousands of commands as root under the operator's login uid),
  and outbound Notice events from build pods. → The policy drops system reads, leases, events and
  health checks; labels stay low-cardinality; `falco_outbound_log_enabled` switches the Notice
  rule off. The live check measures the ingestion rate against the Loki limits, and raises them
  only if needed.
- **Alert noise at first rollout** (writes below `/etc` by entrypoints, exec by operators or
  automation, node-address connections by host agents). → Exception lists are role defaults. The
  live check watches Alertmanager for 24 hours and fills the lists before the change is marked
  done.
- **Each Falco alert also gives a "resolved" message in ntfy**, because the ntfy route has
  `send_resolved: true`. → Accepted for now. A Falco-specific route without resolved messages
  would be a monitoring change, left as a follow-up if it proves noisy.
- **kube-apiserver restart on a single-node cluster** makes the API unavailable for about 30–60 s.
  → The role waits on `/readyz`. The README tells operators to expect it.
- **A wrong policy or flag stops the API server from starting.** → The manifest backup sits
  outside the manifests directory, and the README revert copies it back. The API server offers
  no dry run for a policy, so the gate is `serial: 1` itself: a manager that does not answer
  `/readyz` within the timeout fails the play before the next manager is touched, and the
  error message names the backup to restore.
- **k8saudit on plain HTTP over loopback**: any local process can post forged audit events to
  Falco. → It is loopback only, on hosts where only operators have shells. The real record is the
  API's audit file, which the webhook does not feed.
- **The plugin's `open_params` might not bind to a specific address** (it might listen on all
  interfaces). → A live check probes the port from a pod. If it is exposed, the k8saudit
  container gets a `ufw` deny rule for 9765 on non-loopback interfaces from `baremetal_host`'s
  firewall tasks, and the spec still holds.
- **AppArmor stacking** may block `bpf()`, or block Fluent Bit reading `/var/log/audit`. → Decision 3
  covers the first; the live check verifies the second, and the `yakir-container` profile gets a
  read rule if needed.
- **auditd conflicts with another audit consumer** on a shared host (for example an EDR agent
  using the netlink socket). → Only one daemon owns the socket; the role fails with a clear
  message if another process holds it, instead of fighting over it.

## Migration Plan

Live cluster, in this order:

1. `deploy-yakir --ansible-tags auditd`: auditd on every host.
2. `deploy-yakir --ansible-tags apiserver-audit`: one manager at a time, each kube-apiserver
   restarts once.
3. `deploy-yakir --ansible-tags logcollect,falco`: Fluent Bit rolls out, and the Falco releases
   are installed.
4. `deploy-yakir --ansible-tags bench`: check the audit-log checks pass.

Replay each tag and check that it reports `changed=0`.

**Revert** (README):
- `helm -n kube-falco uninstall falco`, `kubectl delete ns kube-falco` (takes the k8saudit
  DaemonSet with it), and
  remove `/usr/share/yakir/falco-plugins`;
- on each manager: copy `/etc/kubernetes/kube-apiserver.yaml.bak-yakir` back into
  `manifests/`, remove the audit keys from `kubeadm-config`, and delete `/etc/kubernetes/audit`;
- on each host: delete `50-yakir.rules`, run `augenrules --load`, and optionally purge `auditd`;
- replay `logcollect` with a checkout from before this change.

## Open Questions

- The exact exception lists (images, users, trusted namespaces) come from the live observation
  window. Their shape is fixed now; only their values change.
- Falcosidekick's `expireafter` value. A shorter value resolves sooner but means more ntfy
  messages. Start at 600 s and tune it.

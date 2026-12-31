# Design

## Context

- The first manager runs `kubeadm init --config /etc/kubernetes/kubeadm.conf` in one blocking
  command. Other managers run `kubeadm join` with a `controlPlane` section (`kubeadm.yml`). etcd
  starts inside that command, so whatever must be true for a non-root etcd has to be true before
  it runs.
- `kubeadm.conf.j2` (InitConfiguration + ClusterConfiguration + KubeletConfiguration) and
  `kubeadm-join.conf.j2` use `kubeadm.k8s.io/v1beta3`, where `extraArgs` is a map and
  `patches.directory` exists on InitConfiguration and JoinConfiguration. A joining manager reads
  ClusterConfiguration from the `kubeadm-config` ConfigMap, so flags set at init reach every
  manager.
- Kubelets already run with `serverTLSBootstrap: true`. Today their serving CSRs are approved
  by `postinstall`'s "Sign pending certificates" task, which approves every pending CSR once.
- The pkgs.k8s.io debs ship `/lib/systemd/system/kubelet.service` (kubelet) and
  `/lib/systemd/system/kubelet.service.d/10-kubeadm.conf` (kubeadm), both 0644. kube-bench
  0.15.0 checks the first existing path of its `svc` list for 4.1.1. On these hosts that is
  `/lib/systemd/system/kubelet.service`. For 4.1.9 it checks `/var/lib/kubelet/config.yaml`,
  which kubeadm writes 0644.
- `group_vars/leader/bench` sets `becnh_cis_version`, a typo, so the role default `1.8` wins
  over `global_bench_cis_version: "1.12"`.
- The base branch `feat/falco-auditd-audit-log` adds the audit flags to `apiServer.extraArgs`
  in the same template. Expect a merge conflict on rebase; resolve it by keeping both sets of
  keys.

## Goals / Non-Goals

**Goals:**
- A fresh install, single node or multi-manager, comes up with every finding above fixed.
- Replays stay idempotent and never restart etcd or the kubelet for these settings.

**Non-Goals:**
- Changing the static pod manifests of a running cluster: it is about to be rebuilt.
- kubeadm's `RootlessControlPlane` feature gate: still alpha, and it names its users
  `kubeadm-etcd` etc., which fails 1.1.12 anyway.
- Running the API server, controller manager or scheduler as non-root.
- Checks introduced by moving to CIS 1.12, other than the ones listed in the proposal: they are
  reported by the new summary and handled in their own change.

## Decisions

### etcd user, data directory and patch (`k8s/tasks/etcd_user.yml`, managers only, before kubeadm)
- `getent` first. When there is no `etcd` account, `ansible.builtin.group` /
  `ansible.builtin.user` create it: `etcd`, `system: true`, `shell: /usr/sbin/nologin`,
  `create_home: false`, `home: /var/lib/etcd`.
- An existing account is reused untouched only if its UID is below 1000 and its shell is a
  no-login one. Otherwise the run fails: that account would own every Secret's datastore. The UID and GID are read from the modules' results, per host, rather than fixed
  numbers. A fixed UID could collide with an account on a shared host. The patch is a local
  file on each manager, so per-host values are enough.
- `/var/lib/etcd`: `etcd:etcd 0700`, not recursive. kubeadm's preflight only needs it empty, and
  kubeadm's `MkdirAll` keeps an existing directory's owner.
- `/etc/kubernetes/patches/etcd+strategic.yaml` (0644), rendered from
  `templates/etcd+strategic.yaml.j2`: a pod-level `securityContext` with `runAsUser`,
  `runAsGroup` and `runAsNonRoot: true`. Strategic merge keeps kubeadm's `seccompProfile`.
  `patches.directory` is added to InitConfiguration, and to JoinConfiguration inside the
  existing manager-only block (workers have no etcd and no patch directory).
- *Alternative rejected:* an init container that chowns as root. The etcd image is distroless
  (no `chown`), so it would need a second image at control-plane boot.

### etcd serves with its own copies of its certificates (review finding: CIS 1.1.19)
CIS 1.1.19 (Automated) wants every file under `/etc/kubernetes/pki/` owned `root:root`, so etcd
cannot own kubeadm's `pki/etcd/{server,peer}.*`.
- **The copies.** etcd reads copies in `/etc/kubernetes/etcd-tls`.
  - The directory is `root:<etcd gid> 0750`, so root writes it without `CAP_DAC_OVERRIDE` and etcd may enter it.
  - Each file is `etcd:etcd 0600`.
- **Wiring.** `etcd.local.extraArgs` (`cert-file`, `key-file`, `peer-cert-file`, `peer-key-file`) point etcd at them, and the patch mounts the directory read-only. The trusted CA stays `pki/etcd/ca.crt` (0644).
- **The sync script** is `/usr/local/libexec/yakir-etcd-tls-sync`, rendered per host with the UID and GID.
  - It copies a file only when its content, owner or mode differ.
  - It writes through a temporary file and a rename, so etcd never reads half a key.
  - It prints `copied <name>`, which the Ansible tasks use for `changed_when`.
- **Out-of-band renewals.** `yakir-etcd-tls-sync.path` (`PathChanged=` on the four originals) starts `yakir-etcd-tls-sync.service`, a oneshot sandboxed with `ProtectSystem=strict`, `ReadWritePaths` on the copies, and only `CAP_CHOWN` and `CAP_FOWNER`.
  - This covers `kubeadm certs renew` and `kubeadm upgrade`.
  - systemd drops a change made while the service runs (the path unit is unwatched until it
    ends), and `renew all` writes the peer then the server files in turn: `yakir-etcd-tls-sync.timer`
    (5 min after boot, then hourly) runs the same script as a backstop, and a `flock` on
    `etcd-tls/.lock` keeps two runs apart. The service may read the copies
    (`CAP_DAC_READ_SEARCH`) so an unchanged file is not rewritten.
  - etcd reloads its certificates on every new connection, so a renewal needs no restart.
- **First manager:** `kubeadm init phase certs all --config /etc/kubernetes/kubeadm.conf` (`creates: pki/etcd/server.key`), then the sync script, then the existing `kubeadm init`. init reuses the certificates that already exist.
- **Joining manager:** `kubeadm join phase control-plane-prepare download-certs --config …` and `kubeadm join phase control-plane-prepare certs --config …` (`creates` the same key), then the sync script, then the existing `kubeadm join`.
  - Its preflight checks that the manifests directory and `/var/lib/etcd` are empty, not `pki/`.
  - Its download-certs phase rewrites only the shared CAs, and its certs phase reuses the server and peer files.
  - `download-certs` keeps its output visible: no secret is on its command line, and a failure must show why.
- *Alternatives rejected:*
  - etcd owning kubeadm's files: fails 1.1.19.
  - Group or ACL read access: the ACL mask shows as 640, which fails 1.1.21.
  - Copies refreshed only by a replay: a renewal between replays would leave etcd serving an expiring certificate.

### Control-plane flags (`kubeadm.conf.j2`)
```yaml
apiServer:
  extraArgs:
    profiling: "false"
    kubelet-certificate-authority: /etc/kubernetes/pki/ca.crt
controllerManager:
  extraArgs:
    profiling: "false"
scheduler:
  extraArgs:
    profiling: "false"
```
The controller manager signs kubelet-serving CSRs with the cluster CA (`ca.crt`), which is what
the API server then trusts.

### CSR approver (new role `csr_approver`, leader play, right after `cni`)
- Chart `kubelet-csr-approver` from `https://postfinance.github.io/kubelet-csr-approver`, pinned
  at **1.2.16**. 1.3.0 was released the day this was designed; Dependabot does not track Helm
  pins here, so bump it by hand. It goes in namespace `kube-csr-approver` at Pod Security
  `restricted`; the chart's default security context already complies. The role follows the
  `reloader` role's pattern: namespace, `helm_repository`, `helm`.
- Values:
  - `providerRegex`: `^(<name1>|<name2>…)$` from `global_k8s_managers + global_k8s_nodes`
    names, each passed through `regex_escape`;
  - `providerIpPrefixes`: each node's `ip/32`;
  - `bypassDnsResolution: true`: bare-metal node names need not resolve in cluster DNS;
  - `allowedDnsNames: 1` (the default: the node name only);
  - `maxExpirationSeconds`: the chart default;
  - `image.tag`: `v<chart version>@sha256:…` (the multi-arch index), pinned like the gpu role's images;
  - `nodeSelector` `node-role.kubernetes.io/control-plane: ""`. Its token can approve any kubelet
    serving CSR, and NodeRestriction keeps a worker from giving itself that label.

  The approver also checks that the requester is `system:node:<name>`.
- *Requesters (review finding):* the approver checks a CSR's names and addresses, and that the
  requester is `system:node:<CN>`, but not that this node is in the inventory, and a CSR with
  only IP SANs skips its DNS checks. A bootstrap token (24 h, written to every host's
  `kubeadm.conf`) can mint a client certificate for any node name. So a ValidatingAdmissionPolicy,
  `kubelet-serving-requesters`, created before the approver, refuses a CSR for signer
  `kubernetes.io/kubelet-serving` unless `request.userInfo.username` is
  `system:node:<inventory name>`. `kubeadm.conf` becomes root's, mode 0600.
- *Known limit:* the IP check is against the whole set of inventory addresses, not the
  requesting node's own. A rooted inventory node could obtain a serving certificate for another
  node's IP, and its DNS name only has to start with the node's name. The spec states this
  guarantee. A dedicated kubelet-serving CA
  (`--cluster-signing-kubelet-serving-{cert,key}-file`), which would make such a certificate
  useless for anything but a kubelet, is a follow-up.
- Placed after `cni` because it needs pod networking, and before `postinstall`, whose
  metrics-server talks to the kubelets. Between `kubeadm init` and this point no task uses
  `logs`/`exec`/the node proxy; the cni role was checked for that.
- Then a wait, per node: `kubectl get --raw /api/v1/nodes/<name>/proxy/healthz`
  (`until` rc 0, about 5 min). It goes through the API server's verified TLS path, so it is a
  direct functional test of 1.2.5 and of the approval.
- The postinstall "Sign pending certificates" task is removed. Node client certificates keep
  being auto-approved by kubeadm's bootstrap RBAC.
- *Alternative rejected:* a yakir systemd timer that approves CSRs (decided with the user): it
  would be home-grown security logic.

### Kubelet files (`k8s/tasks/kubelet_files.yml`, every node, after kubeadm, tag `kubelet-files`)
- `dpkg-statoverride --list <path>`, read with `changed_when: false` and `failed_when` rc not in
  {0, 1}. When the result is not `root root 0600 <path>`, run
  `dpkg-statoverride --force-statoverride-add --update --add root root 0600 <path>`. This
  applies to the two dpkg paths above, as dpkg knows them (`/lib/...`). dpkg reapplies the
  override on every package upgrade. systemd needs no reload for a mode change.
- `ansible.builtin.file` sets `/var/lib/kubelet/config.yaml` to `root:root 0600`. kubeadm
  rewrites it in place on upgrade, and `kubelet_limits.yml`'s `lineinfile` keeps its mode.

### Bench role
- Fix the key in `group_vars/leader/bench` to `bench_cis_version`.
- Replace the full stdout dump with two debug messages: the lines matching `^\[FAIL\]`, and the
  totals block (lines matching `checks (PASS|FAIL|WARN|INFO)`). The saved report stays as it is.

## Risks / Trade-offs

- [The joining-manager phase sequence can't be exercised here: there is only one manager
  today, and `deploy-to-baremetal` is never run by an agent] → It is written to kubeadm's
  documented phases. A live task covers it when a second manager joins. Until then the spec
  scenario stays unchecked.
- [Moving to CIS 1.12 may surface new FAILs] → They are listed by the new summary. The ones
  outside this change's list are recorded as follow-ups, not fixed here.
- [A future `kubeadm upgrade apply/node` without the patches would keep etcd's flags (they are
  in the `kubeadm-config` ConfigMap) but drop the mount of `/etc/kubernetes/etcd-tls`: etcd would
  not start and kubeadm would roll the upgrade back] → The README tells the operator to always
  pass `--patches /etc/kubernetes/patches`. The copies cannot live in a directory kubeadm already
  mounts: `pki/` is what 1.1.19 checks, and a joining manager's `/var/lib/etcd` must be empty.
- [Approver down at renewal time] → The kubelet keeps its old certificate until expiry and
  retries the CSR. The approver runs two replicas with leader election.
- [An inventory node whose kubelet advertises an extra address] → Its CSR is refused, and the
  install's reachability wait fails and names the node. That is the intended signal.

## Migration Plan

The cluster is wiped and reinstalled with this change, so there is no in-place migration. On a
cluster installed before it, a replay:

- creates the user, the patch, the directory ownership, the certificate copies and the path unit;
- installs the approver;
- sets the file modes;

but leaves the static pod flags and the etcd UID unchanged. On such a cluster, `--patches` must
not be passed to `kubeadm upgrade`: the patch would restart etcd as `etcd` on a data directory
whose contents are still root's. The README says so. Rollback is reverting the PR; a
running cluster needs nothing undone beyond `helm -n kube-csr-approver uninstall
kubelet-csr-approver` and `dpkg-statoverride --remove` on the two unit files.

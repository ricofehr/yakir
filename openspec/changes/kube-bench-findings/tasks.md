# Tasks

## 1. Control-plane flags

- [x] 1.1 Add `apiServer.extraArgs` (`profiling: "false"`, `kubelet-certificate-authority: /etc/kubernetes/pki/ca.crt`), `controllerManager.extraArgs` and `scheduler.extraArgs` (`profiling: "false"`) to `ansible/roles/k8s/templates/kubeadm.conf.j2`. Verify: render the template with sample vars (`ansible -m template` to a scratch file, or a Jinja render) and check that the YAML documents parse and carry the keys.

## 2. Non-root etcd

- [x] 2.1 Create `ansible/roles/k8s/tasks/etcd_user.yml` (managers only): system group/user `etcd` (nologin, no home created), `/var/lib/etcd` `etcd:etcd 0700` (not recursive), and `/etc/kubernetes/patches/etcd+strategic.yaml` from the new `templates/etcd+strategic.yaml.j2` with the user's UID/GID. Import it from `tasks/main.yml` before `kubeadm.yml`, with a tag. Verify: `ansible-lint` clean from `ansible/`, and the rendered patch parses.
- [x] 2.2 Add `patches.directory: /etc/kubernetes/patches` to InitConfiguration in `kubeadm.conf.j2` and, inside the manager-only block, to JoinConfiguration in `kubeadm-join.conf.j2`. Verify: render both templates for a manager and a worker; only managers carry `patches`.
- [x] 2.3 In `tasks/kubeadm.yml`: before `kubeadm init`, run `kubeadm init phase certs all --config` on the first manager (`creates` `pki/etcd/server.key`) and the sync script. Before a manager's `kubeadm join`, run `join phase control-plane-prepare download-certs` and `... certs` with `--config`, then the sync script. etcd's copies live in `/etc/kubernetes/etcd-tls` (set by `etcd.local.extraArgs` and the patch's mount), and `yakir-etcd-tls-sync.path` copies them again after a renewal. kubeadm's `pki/` stays `root:root` (CIS 1.1.19). An existing `etcd` account with a login shell or a non-system UID fails the run. Verify: `ansible-lint` clean; kubeadm 1.35 `config validate` and an etcd-phase dry run show the patch, the mount and the flags; the rendered script passes shellcheck and, run twice as root in a container, copies once then reports nothing.
- [x] 2.4 Document it in `README.md` (a "Control-plane hardening" section): etcd runs as `etcd`, which files it owns, and that a `kubeadm upgrade` must be passed `--patches /etc/kubernetes/patches`. Verify: the section reads correctly and names no host-specific values.

## 3. Kubelet serving certificates

- [x] 3.1 Create role `ansible/roles/csr_approver` (`defaults/main.yml` with namespace, chart repo and version 1.2.16; `tasks/main.yml` creating namespace `kube-csr-approver` at PSA `restricted`, the Helm repo, and the release with `providerRegex` built from the inventory node names via `regex_escape`, `providerIpPrefixes` from their IPs as `/32`, and `bypassDnsResolution: true`), plus `group_vars/leader/csr_approver` wiring the topology. Verify: `ansible-lint` clean; `helm template` of the pinned chart with the rendered values succeeds and produces the expected Deployment.
- [x] 3.2 In the same role, wait for each inventory node until `kubectl get --raw /api/v1/nodes/<name>/proxy/healthz` succeeds (retries ~5 min), failing with the node's name otherwise. Verify: `ansible-lint` clean; the task loops over every manager and worker.
- [x] 3.3 Wire `csr_approver` into `ansible/playbook.yml` right after `cni` (tags `cluster`, `csr-approver`) and remove "Sign pending certificates" from `roles/postinstall/tasks/main.yml`. Verify: `ansible-playbook --syntax-check` and `--list-tasks` show the new order.
- [x] 3.4 Document the approver in `README.md`: components table row, what it approves, and the renewal behaviour. Verify: the table and section are consistent with the role defaults.

## 4. Kubelet file permissions

- [x] 4.1 Create `ansible/roles/k8s/tasks/kubelet_files.yml`: an idempotent `dpkg-statoverride` (`root root 0600`) for `/lib/systemd/system/kubelet.service` and `/lib/systemd/system/kubelet.service.d/10-kubeadm.conf`, and `/var/lib/kubelet/config.yaml` `root:root 0600`. Import it in `tasks/main.yml` after `kubeadm.yml` (tag `kubelet-files`). Verify: `ansible-lint` clean; the statoverride check task reports `changed` only when the override differs.
- [x] 4.2 Mention the file modes and the statoverride in the README hardening section. Verify: the section names the two dpkg paths and how to remove the overrides.

## 5. Bench role

- [x] 5.1 Fix `becnh_cis_version` to `bench_cis_version` in `ansible/group_vars/leader/bench`, and in `roles/bench/tasks/main.yml` replace the full stdout dump with the `[FAIL]` lines and the totals. Verify: `ansible-lint` clean; a Jinja check of the filters against a sample kube-bench output selects the expected lines.

## 6. Integration

- [x] 6.1 Run the repository gates: `ansible-lint` from `ansible/`, `shellcheck -x deploy-to-baremetal deploy-lib.sh`, `python3 -m unittest discover -s tests`, `tests/deploy-lib-test.sh`, `.github/scripts/release-test.sh`; all pass.
- [x] 6.2 Add a `### Bug Fix` bullet set to `CHANGELOG/unreleased.md` and drop the CIS TODO line from the README. Verify: `release-test.sh` still passes.
- [ ] 6.3 Live (human, after the fresh install):
  - The bench role's summary shows none of 1.1.12, 1.1.19, 1.2.5, 1.2.15, 1.3.2, 1.4.1, 4.1.1, 4.1.9 as FAIL.
  - `crictl inspect` of etcd shows the `etcd` UID.
  - `kubectl logs` works.
  - `kubectl get csr` shows the serving CSRs approved by the approver, and its pods run on managers only.
  - A second replay reports `changed=0` and etcd's container start time is unchanged.
  - `sudo kubeadm certs renew all`, then within an hour `cmp` of each of the four `etcd-tls` copies against its original in `pki/etcd` succeeds, and etcd stays Ready.
  - A kubelet serving CSR created with a bootstrap token's client identity (a name not in the inventory) is refused by the `kubelet-serving-requesters` policy.
  - `/etc/kubernetes/kubeadm.conf` is `root:root 0600` on every node.
  - Deleting `/var/lib/kubelet/pki/kubelet-server-current.pem` and restarting the kubelet gets a new serving CSR approved.
  - A CSR crafted with the node's kubelet credentials and a non-inventory IP is denied.
  - `sudo apt-get install --reinstall kubelet kubeadm` leaves both unit files at 600.
- [ ] 6.4 Live (human, when a second manager joins): its etcd starts as its own `etcd` user, joins without a crash loop, and its kubelet serving CSR is approved. With a worker in the cluster, no approver pod runs on it.
- [ ] 6.5 Live (human, before the wipe, on the running cluster): a `--ansible-tags kubelet-files,csr-approver` replay sets both kubelet unit files and `config.yaml` to 600 without restarting the kubelet (`systemctl show -p ActiveEnterTimestamp kubelet` unchanged).
- [ ] 6.6 Live (human, on a scratch host or VM, not the cluster): with an `etcd` account whose shell is `/bin/bash`, the run stops at the etcd account check naming the account, and `getent passwd etcd` is unchanged. With the approver scaled to 0, the role's kubelet reachability wait fails naming the node.

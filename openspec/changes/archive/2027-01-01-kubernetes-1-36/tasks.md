# Tasks

## 1. Kubernetes, runtime and kubeadm

- [x] 1.1 `group_vars/all/global`: `global_kubernetes_version: "1.36"`, exact patch `.8`, `global_kubernetes_python_version: "36.0.3"`, `global_crio_version: "1.36"`; align the `k8s` and `crio` role defaults; verify the `k8s/tasks/packages.yml` and `apt_keyring.yml` URLs resolve to `v1.36` (grep) and that the key fingerprint pin is unchanged
- [x] 1.2 `kubeadm.conf.j2` and `kubeadm-join.conf.j2` → `kubeadm.k8s.io/v1beta4`, every `extraArgs` (apiServer incl. the audit args, controllerManager, scheduler, etcd.local) as `{name, value}` lists; verify by rendering both templates with representative variables (one manager, one worker, audit on) and checking each document's keys against the v1beta4 types of kubeadm v1.36.8
- [x] 1.3 Check `apiserver_audit.yml` still reads a v1beta4 stored configuration with the rendered argument list unchanged (no diff → `k8s_audit_config_missing` false) by evaluating its expressions on the rendered ClusterConfiguration

## 2. Component pins and checksums

- [x] 2.1 `global`: Cilium 1.20.6, Calico v3.33.1, Flannel v0.29.0, Gatekeeper 3.24.0, metrics-server v0.9.2, cert-manager v1.22.0, Traefik chart 43.4.0, Velero 1.18.5 / chart 12.2.6 / plugin v1.14.5, kube-bench 0.17.0 + CIS `2.0`, fluent-bit 0.59.1, Loki 22.8.4, Prometheus 31.3.4, Grafana 15.9.0, Reloader 2.2.21, Reflector 10.0.81, csr-approver 1.3.0, Argo CD 10.21.2, CNPG 0.30.0, Tempo 3.2.2, OTel collector 0.185.2 / operator 0.132.0, Kube-OVN v1.17.6, local-path v0.0.39; verify each against its chart index or GitHub release (`helm search repo --version`, `gh release view`)
- [x] 2.2 Digests/checksums: csr-approver image `sha256:5d517108…` in `global` and the role default, Kube-OVN chart sha256 in `kube_ovn/vars`, local-path manifest sha256 in `csi/defaults`; verify each by recomputing from the downloaded artifact (and the index digest where published)
- [x] 2.3 Align the stale version defaults of the roles `group_vars` overrides (`cni`, `cert_manager`, `backup`, `bench`, `postinstall`, `k8s`, `tracing`, `logcollect`, `monitoring`, `reloader`, `reflector`, `csr_approver`, `gitops`, `kube_ovn`, `csi`, `ingress`); verify with a grep that no role default names an older version than its global

## 3. Chart values for the new majors

- [x] 3.1 `ingress`: `service.spec.type: NodePort`; verify `helm template traefik 43.4.0` with the role values passes the chart schema and kubeconform 1.36.8, and the Service is NodePort 30080/30443
- [x] 3.2 `cert_manager`: `crds.enabled: true` instead of `installCRDs`; verify the render includes the CRDs and passes kubeconform
- [x] 3.3 `monitoring` Prometheus 31.3.4: render with the role values; verify node-exporter args contain the chart defaults plus `--collector.drm` when on and only the defaults when off, the alert rules and scrape configs render, kubeconform passes
- [x] 3.4 `monitoring` Grafana: repository `grafana-community` (`https://grafana-community.github.io/helm-charts`), chart `grafana-community/grafana` 15.9.0; verify the render passes the chart schema, keeps one replica, `Recreate`, no init-chown container, sidecars and dashboard provider paths, and kubeconform passes
- [x] 3.5 `logcollect` Loki: chart `grafana-community/loki` 22.8.4, values adapted to the monolithic mode (single replica, filesystem storage, retention and limits, gateway with basic auth and `maxSurge: 0`, tracing env); verify the render passes the schema and kubeconform, then diff Service names and pod labels against 7.3.0 and fix `loki-networkpolicy.yml.j2`, the Loki datasource, Fluent Bit's output and the OTel collector's Loki exporter if any moved
- [x] 3.6 `logcollect` fluent-bit 0.59.1, `tracing` (Tempo 3.2.2, collector 0.185.2, operator 0.132.0), `gitops` (Argo CD 10.21.2, CNPG 0.30.0), `reloader`, `reflector`, `csr_approver` 1.3.0, `cni` Cilium 1.20.6: render each with its role values; verify no removed key is set (chart schemas, warnings) and kubeconform 1.36.8 passes
- [x] 3.7 `backup`: Velero `image.tag: v{{ backup_velero_version }}`, drop the `bitnamilegacy/kubectl` override and `backup_kubectl_version` (chart 12 only uses kubectl in the namespace-label and CRD-cleanup jobs, both off; its default is `registry.k8s.io/kubectl` at the cluster's version); verify the render shows velero v1.18.5 and plugin v1.14.5, a render with `cleanUpCRDs: true` shows `registry.k8s.io/kubectl:v1.36.8` (tag exists upstream), kubeconform passes
- [x] 3.8 Record the render commands and results (chart, version, pass) in the verification notes of this change

## 4. kube-bench

- [x] 4.1 `bench` role: replace the binary when `kube-bench version` differs from `bench_version` (no change when equal), run `cis-{{ bench_cis_version }}`; verify `cis-2.0` exists in the 0.17.0 release archive's `cfg/`, and ansible-lint passes

## 5. Collections

- [x] 5.1 `ansible/requirements.yml`: community.general 12.6.8, ansible.posix 2.2.2, community.crypto 3.7.0; `FALLBACK` lines with the commits their tags point to (`gh api …/git/ref/tags/…`, annotated tags dereferenced); verify `.github/scripts/install-collections.sh` installs and checks them, then `ansible-lint` from `ansible/` is clean at profile production

## 6. Docs

- [x] 6.1 README components table (Kubernetes v1.36.8, Crio v1.36, every changed row with the app version it ships, Loki/Grafana source, kube-bench `cis-2.0`) and any README passage naming a changed chart repo or benchmark; verify with a grep for the old versions
- [x] 6.2 `CHANGELOG/unreleased.md`: Improvement bullets (Kubernetes 1.36.8 and cri-o 1.36, component bumps, grafana-community charts, kubeadm v1beta4) and Bug Fix bullet (kube-bench binary now follows its pin); verify `.github/scripts/release-test.sh` passes

## 7. Checks

- [x] 7.1 Full local gate: `ansible-lint` (from `ansible/`), `shellcheck -x deploy-to-baremetal deploy-lib.sh`, `tests/deploy-lib-test.sh`, `python3 -m unittest discover -s tests`, flake8/black/isort, `.github/scripts/release-test.sh` (CDI is not bumped, so no virtualization case changes)
- [x] 7.2 Scan the diff and the change folder for home paths, RFC 1918 addresses beyond the repository's documented defaults, and key prefixes

## Workflow follow-up

- Owner: wipe the host and run `./deploy-to-baremetal` afresh (the live check), then tick the live behaviour in a follow-up PR if needed.
- Follow-ups: Kubernetes 1.37 with Cilium 1.21; 1.38 with cri-o 1.38 and a KubeVirt release validating it; Velero 1.19 once its chart ships.

## Verification notes

Each chart was rendered with the values of its role task (group_vars, role defaults and vars, inventory facts replaced by RFC 5737 placeholders) through `helm template --kube-version 1.36.8 --include-crds`, then checked with `kubeconform -strict -kubernetes-version 1.36.8` (custom resources against the datreeio CRDs catalog; CRDs themselves are skipped). All pass, no invalid object:

| Role | Chart | Version | Objects (valid / skipped) |
|---|---|---|---|
| ingress | traefik/traefik | 43.4.0 | 8 / 25 CRDs |
| cert_manager | jetstack/cert-manager | v1.22.0 | 44 / 6 CRDs |
| monitoring | prometheus-community/prometheus (drm on and off) | 31.3.4 | 24 / 0 |
| monitoring | grafana-community/grafana | 15.9.0 | 14 / 0 |
| logcollect | grafana-community/loki (Monolithic) | 22.8.4 | 13 / 0 |
| logcollect | fluent/fluent-bit | 0.59.1 | 7 / 0 |
| tracing | opentelemetry-operator | 0.132.0 | 16 / 4 CRDs |
| tracing | grafana-community/tempo | 3.2.2 | 5 / 0 |
| tracing | opentelemetry-collector | 0.185.2 | 6 / 0 |
| gitops | argo/argo-cd | 10.21.2 | 43 / 3 CRDs |
| gitops | cnpg/cloudnative-pg | 0.30.0 | 11 / 11 CRDs |
| reloader | stakater/reloader | 2.2.21 | 6 / 0 |
| reflector | emberstack/reflector | 10.0.81 | 4 / 0 |
| csr_approver | kubelet-csr-approver | 1.3.0 | 6 / 0 |
| cni | cilium/cilium | 1.20.6 | 25 / 0 |
| cni | flannel/flannel | v0.29.0 | 5 / 0 |
| backup | vmware-tanzu/velero | 12.2.6 | 14 / 13 CRDs and locations |
| falco | falco (pinned archive, sha256 matches) | 9.2.2 | 11 / 0 |
| gpu | k8s-gpu-dra-driver (pinned archive, sha256 matches) | v1.1.0 | 7 / 0 |
| kube_ovn | kube-ovn-v2 (pinned archive, sha256 matches) | v1.17.6 | 56 / 25 CRDs |

Manifests: metrics-server v0.9.2 `components.yaml` and local-path v0.0.39 (sha256 matches the pin) validate, 9 / 9 each. The kubeadm init and join configurations (manager and worker) pass `kubeadm config validate` of kubeadm v1.36.8, and the same init file fails with `v1beta3` on the list-shaped `extraArgs`. `apiserver_audit.yml`'s drift check reports nothing on kubeadm's own serialization of the rendered ClusterConfiguration.

The bench role's own tasks were run twice as root in a Linux arm64 container, with a fake `/usr/local/bin/kube-bench` printing `0.15.0` first: run 1 downloaded, extracted and installed the pinned binary (`kube-bench version` then prints `0.17.0`) and ran `cis-2.0`; run 2 skipped the three install tasks and reported `changed=0`.

Review follow-ups, in the same change:

- cri-o is installed as `cri-o={{ crio_version }}.*`, so a host reset with kubeadm (which keeps its packages) moves to the 1.36 stream instead of keeping 1.35, and the crio role refuses a cri-o stream other than the Kubernetes minor.
- Every Helm install from a repository sets `update_repo_cache: true`: repositories and their cached indexes outlive `kubeadm reset`, and a stale index lacks the newer pinned chart versions.
- kube-bench's archive is pinned by sha256 per architecture (its release `checksums.txt`), downloaded into a private temporary directory, and extracted into `/usr/local/share/kube-bench`, owned by root: kube-bench runs its checks' audit commands as root, and those checks are no longer refreshed on every run. The archive and binary earlier runs left in the home directory are removed; an old `~/cfg` is left alone (too generic a name to delete on a shared host).
- The Velero CLI follows its pin the same way (version read back, archive pinned by sha256, private temporary directory, installed root-owned) instead of `creates:` over a predictable `/tmp` path.
- The unused `k8s_version` variable is removed.

Both were run twice as root in a Linux arm64 container from an older fake binary: run 1 installs the pinned version (kube-bench `0.17.0`, `velero version --client-only` `v1.18.5`), run 2 skips every install task and reports `changed=0`; the checks are root-owned and no download directory is left behind.

## Context

See proposal.md for why this change is made.

**How versions are wired.** Every version lives in `ansible/group_vars/all/global`, and each role reads it through its `group_vars` file, for example `cert_manager_version: "{{ global_cert_manager_version }}"`. The roles' `defaults/main.yml` hold older values that are always overridden; some are years out of date (`cni_cilium_version: 1.13.4`, `bench_version: 0.7.0`).

**Where digests and checksums live:**
- role `vars`: kube-ovn, multus, virtualization, gpu, falco;
- role `defaults`: csi (local-path), csr_approver (image digest, mirrored in `global_csr_approver_image_digest`).

**What upstream tests** (read on 2027-01-01, see the specs):
- Cilium 1.20.6 tests Kubernetes 1.33–1.36; its CI at that tag stops at 1.36.
- KubeVirt v1.10 runs CI lanes on 1.35, 1.36 and 1.37. CDI v1.67 ships 1.34–1.37 test providers.
- cert-manager 1.22 covers 1.34–1.38. Argo CD 3.6 covers 1.34–1.37, CNPG 1.31 covers 1.35–1.37, and the OTel operator 0.165 covers 1.25–1.37.
- metrics-server 0.9 needs 1.34 or later; Kube-OVN needs 1.29 or later; the AMD driver chart needs 1.32 or later; Traefik 43 needs 1.30 or later.
- Velero 1.18: "1.18-latest". Gatekeeper: "the current Kubernetes Supported Versions".
- cri-o has a 1.36 stream (1.36.10).
- The `kubernetes` Python client 36.x is the ✓ match for 1.36.

**Sources of the pinned artifacts.** The Helm repositories added on a manager persist across a `kubeadm reset`. So does `/usr/local/bin/kube-bench`.

## Goals / Non-Goals

**Goals:**
- A fresh install at Kubernetes 1.36.8 where every component's values render against its new chart and validate against the 1.36 API schemas.
- Role defaults that no longer mislead a reader.

**Non-Goals:**
- Any in-place upgrade path, or migration of live objects (PVCs, CRs, Helm releases).
- Kubernetes 1.37 or 1.38, Velero 1.19, and major versions of the Ansible collections.
- Changing what a component does. Only versions, chart sources, and the values the new majors need change.

## Decisions

### 1. Target 1.36.8, not 1.37 or 1.38
1.36 is the newest minor that the upstream of every installed component tests, and the runtime has a release for it. The alternatives were put to the owner:
- 1.38.0 fails on cri-o (no release), KubeVirt and CDI.
- 1.37.4 fails only on Cilium, which is the primary CNI.

The owner chose 1.36.8.

### 2. kubeadm `v1beta4` now, although 1.36 still accepts `v1beta3`
1.37 removes `v1beta3`, so the follow-up would have to do this anyway. Doing it on the fresh install means it never has to be done on a live cluster.
- Every `extraArgs` map becomes a list of `{name, value}`: apiServer, controllerManager, scheduler, etcd.local.
- The audit arguments from `k8s_audit_extra_args` are rendered the same way, `dict2items` sorted by name, as `apiserver_audit.yml` already writes them.
- `apiserver_audit.yml` keeps its `v1beta3` branch, which reads clusters built before this change, and gains no new logic.

Alternative: keep `v1beta3` until 1.37. Rejected, because it leaves a known removal for later.

### 3. Keep the pkgs.k8s.io key pin
The `v1.36` `Release.key` is byte-identical to `v1.35`'s (sha256 `63eefeef…f822f53`), so `k8s_apt_key_fingerprint` stays. Only the repository minor changes, through `global_kubernetes_version`. cri-o likewise only changes its minor: its OBS key is one key for every stream.

### 4. Grafana and Loki from grafana-community, under the repository name `grafana-community`
- `grafana/grafana` is frozen at 10.5.15 and marked deprecated.
- `grafana/loki` 7.x is maintained for Grafana Enterprise Logs only, and pins OSS Loki at 3.6.11.
- The tracing role already adds `grafana-community` for Tempo, so monitoring and logcollect reuse that repository name and URL.

Re-pointing the existing `grafana` repository name at a new URL would fail, or need `force_update`, on a manager that already has it: repositories survive the wipe. A distinct name avoids that. The stale `grafana` repository entry is left on the host; nothing uses it.

**Grafana 10.5 → 15.9**, changes per major:
- 11: Kubernetes 1.25 or later.
- 12: Grafana 13, with an image renderer token the chart generates.
- 13: distroless image with a read-only root and `/tmp` as an emptyDir.
- 14: values schema validation.
- 15: sidecar credentials renamed.

Our values set none of the removed or renamed keys: no `GF_*__FILE`, no `GF_INSTALL_PLUGINS`, no `/tmp` mount, no sidecar `REQ_*`. We keep `initChownData.enabled: false`, `replicas: 1` and `Recreate`. The render and the schema check confirm it.

**Loki 7.3 → community 22.8.** The changes that hit our values:
- `deploymentMode: SingleBinary` becomes `Monolithic` (major 12), and the `singleBinary` block follows the chart's new key.
- The zero replicas of write/read/backend and the caches are kept explicitly off if the chart still knows those blocks; otherwise they are dropped.
- MinIO is gone from the chart (major 20); we never used it.
- The gateway keeps basic auth and `maxSurge: 0`.
- The monitoring block was refactored (major 18); we don't enable it.
- `loki-networkpolicy.yml.j2` and the datasource are checked against the rendered Service names and pod labels, which major 19 changed for the headless services, and corrected if they moved.

Alternative: stay on `grafana/loki` 7.8.0. Rejected: it is an enterprise-only line with a frozen OSS image.

### 5. Values adapted per breaking major
Each item is checked by rendering the chart with our values:
- **Traefik 43**: `service.type: NodePort` becomes `service.spec.type` (the schema forbids the old key). The `ports.*` and `tracing` values remain valid.
- **cert-manager 1.22**: `installCRDs: true` becomes `crds.enabled: true`. `crds.keep` keeps its default `true`. ECDSA defaults move to P-384; none of our issuers pins an algorithm.
- **Prometheus 31**:
  - node-exporter's `extraArgs: ['--collector.drm']` now adds to `defaultArgs`: node-exporter keeps its filesystem exclusions and gains the drm collector. That is the intended behaviour; it used to lose its defaults.
  - Service discovery moves to `endpointslice` (major 29), and the pods run under the restricted Pod Security context (major 31). Our scrape configs and alert rules are checked in the render.
- **OpenTelemetry collector 0.185**: we already use the `k8s` distribution image and turn the jaeger and zipkin ports off, so the core image's removals don't apply. The render confirms no default receiver references a missing component.
- **OpenTelemetry operator 0.132**: we install the operator only, and no `v1alpha1` `OpenTelemetryCollector` resource is created, so nothing changes.
- **Velero chart 12.2.6**:
  - `image.tag: v{{ backup_velero_version }}` pins the server to 1.18.5; the chart's default is 1.18.2, and the CLI already follows the pin.
  - The `kubectl.image` override to `bitnamilegacy/kubectl:1.33.4`, a frozen and unmaintained image, is removed with `backup_kubectl_version`. Chart 12 upgrades the CRDs with the Velero image and uses kubectl only for the namespace-label and CRD-cleanup jobs, both off here; its default is `registry.k8s.io/kubectl` at the cluster's version.
- **kubelet-csr-approver 1.3.0**: adds events RBAC, with no value change. The image digest is `sha256:5d517108…b270`, read from the ghcr index for `v1.3.0`; the same method returns the current pin for `v1.2.16`.
- **Cilium 1.20**: we set none of the removed keys (`encryption.ipsec.interface`, clustermesh MCS, `CiliumNodeConfig` `v2alpha1`).
- **Argo CD 3.6, CNPG 0.30, Reloader, Reflector, fluent-bit 0.59, Tempo 3.2.2**: no value we set is removed. The render confirms it.

### 6. Digests and checksums re-taken from upstream
Each is computed from the downloaded artifact and cross-checked against the index digest where the repository publishes one:
- Kube-OVN chart `v1.17.6`: `b02229c6…434b`, which equals its `index.yaml` digest.
- local-path `v0.0.39` manifest: `6e588dc2…4103`.
- csr-approver image: as above.

Unchanged versions keep their pins: Multus, CDI, KubeVirt, the AMD driver, Falco, the busybox init image.

### 7. kube-bench follows its pin
Today `Install kube-bench` uses `creates: /usr/local/bin/kube-bench`, so a host keeps the first version it got. The role will read `kube-bench version` and move the extracted binary only when it differs from the pin, keeping the idempotent no-change run. It then runs `--benchmark cis-{{ bench_cis_version }}` with `global_bench_cis_version: "2.0"`. `cis-2.0` is kube-bench 0.17.0's newest generic benchmark; its own mapping assigns it to 1.34–1.35, and it has no entry for 1.36.

The review added three points. The archive is checked against a pinned sha256 per architecture. Its checks move to `/usr/local/share/kube-bench`, owned by root, because kube-bench runs their audit commands as root and they are no longer overwritten on every run. The Velero CLI, installed with the same `creates:` pattern, follows its pin the same way.

### 8. Collections within their major version
- community.general 12.6.8, ansible.posix 2.2.2, community.crypto 3.7.0.
- Each FALLBACK line takes the commit its release tag points to, resolved with `gh api repos/<repo>/git/ref/tags/<tag>`, dereferencing annotated tags. The script's own check verifies them.
- kubernetes.core stays at 6.4.0, the latest 6.x.

### 9. Stale role defaults aligned
Each role default that `group_vars` overrides gets the same value as the global. This covers the version defaults of the `k8s`, `crio`, `cni`, `cert_manager`, `backup`, `bench`, `postinstall` and `tracing` roles. It also covers the roles whose default already matches the old global, which move with it. A reader then sees the real pins in either place.

### 10. Verification is offline
- `ansible-lint`, `shellcheck`, `tests/deploy-lib-test.sh`, the unit tests, and `release-test.sh`.
- `install-collections.sh`, which checks the collection versions and the FALLBACK commits.
- For every chart, `helm template` with the role's values rendered to YAML (Jinja expanded with representative variables), piped to `kubeconform -strict -kubernetes-version 1.36.8`. CRD-backed kinds are skipped, or validated with their schemas where the chart ships them.
- The rendered kubeadm configuration is checked against the `v1beta4` types.

The live check is the fresh install afterwards, done by the owner.

## Risks / Trade-offs

- **[Loki community chart major jumps (6.55 → 22.8) change resource names or labels]** → Render before and after, diff the Service, StatefulSet and label names used by the NetworkPolicy, the Loki datasource, the OTel collector exporter and Fluent Bit's output host, and correct any that moved.
- **[Grafana 13's read-only root breaks a dashboard or datasource provisioning path]** → The provisioning goes through the sidecars and `dashboardProviders` under `/var/lib/grafana`, which stays on the volume. The render checks the mounts. The fresh install is the live test.
- **[Prometheus node-exporter now keeps its default collectors and exclusions]** → Intended. The drm collector requirement still holds; the metric set grows slightly.
- **[kube-bench `cis-2.0` is not mapped to 1.36 by kube-bench itself]** → It is the newest generic benchmark it ships; the role passes it explicitly, so the run does not depend on auto-detection.
- **[A chart's values schema rejects a key we set]** → Caught at render time, before merge.
- **[An artifact is re-published under the same version]** → The pinned checksums make the run fail instead of applying a different artifact.

## Migration Plan

None on a live cluster: the owner wipes the host (`kubeadm reset`, per the README) and runs `./deploy-to-baremetal` afresh after merge.

Rollback: redeploy from the previous release tag, which pins 1.35.2.

## Why

Yakir installs Kubernetes 1.35.2, and most of its charts and components are a few releases behind. Several also rely on things upstream has since moved: the `grafana/grafana` and `grafana/tempo` charts are deprecated, and the open-source Loki chart left the grafana repository. kubeadm's `v1beta3` configuration API is also deprecated: kubeadm 1.37 removed it.

The cluster is down and will be wiped and rebuilt from scratch once this merges. That makes this the cheapest moment to move everything at once: there is no in-place upgrade to stage and no live object to migrate.

**Why 1.36 and not newer:**
- Kubernetes 1.38.0 is out, but cri-o has no 1.38 release yet, and KubeVirt v1.10 does not validate it yet.
- Cilium 1.20.6, the latest stable, tests Kubernetes 1.33 to 1.36; only the unreleased Cilium 1.21 tests 1.37.
- 1.36 is the newest minor that the upstream of every component tests.

So this change targets **1.36.8**. A follow-up moves to 1.37 or 1.38 once Cilium 1.21, and for 1.38 cri-o 1.38 and KubeVirt, are released.

## What Changes

- **Kubernetes 1.35.2 → 1.36.8.**
  - The pkgs.k8s.io `v1.36` repository; its signing key is byte-identical to `v1.35`'s, so the pinned fingerprint is unchanged.
  - cri-o from the `stable:/v1.36` repository (1.36.10).
  - The `kubernetes` Python client 35.0.0 → 36.0.3.
  - The init, cluster and join configurations move from the deprecated `kubeadm.k8s.io/v1beta3` to `v1beta4`, whose `extraArgs` are `{name, value}` lists. This is required from 1.37 on, so it is done now.
- **Every other pinned component goes to its latest stable release**, confirmed against its upstream support statement for 1.36.
  - CNIs: Cilium 1.19.1 → 1.20.6; the unused pins move too, Calico v3.33.1 and Flannel v0.29.0.
  - cert-manager v1.19.4 → v1.22.0: `installCRDs` → `crds.enabled`.
  - Traefik chart 39.0.4 → 43.4.0: Service values move under `service.spec`.
  - Velero: chart 11.4.0 → 12.2.6, with Velero 1.18.0 → 1.18.5 and its AWS plugin v1.14.0 → v1.14.5. Velero 1.19 has no chart yet.
    - The server image follows the Velero pin instead of the chart's default.
    - The frozen `bitnamilegacy/kubectl` image gives way to the chart's `registry.k8s.io/kubectl`, pinned at the cluster's version.
  - kube-bench 0.15.0 → 0.17.0, running its newest generic benchmark `cis-2.0`.
  - fluent-bit chart 0.56.0 → 0.59.1.
  - Prometheus chart 28.13.0 → 31.3.4: node-exporter's `extraArgs` now add to the chart's default arguments instead of replacing them.
  - Smaller chart bumps: Reloader 2.2.21, Reflector 10.0.81, Argo CD chart 10.21.2, CloudNativePG chart 0.30.0, Tempo chart 3.2.2.
  - kubelet-csr-approver 1.2.16 → 1.3.0, with its image digest.
  - OpenTelemetry: collector chart 0.185.2 and operator chart 0.132.0.
  - Kube-OVN v1.17.2 → v1.17.6, with its chart checksum.
  - local-path-provisioner v0.0.38 → v0.0.39, with its manifest checksum.
  - metrics-server v0.9.2; the Gatekeeper pin moves to 3.24.0 (no role installs it).
  - Already at their latest and kept: Multus v4.3.2, CDI v1.67.0, KubeVirt v1.10.0, the AMD GPU DRA driver v1.1.0, Falco chart 9.2.2.
- **Grafana charts move to grafana-community.**
  - Grafana: `grafana/grafana` 10.5.15 → `grafana-community/grafana` 15.9.0 (Grafana 13).
  - Loki: `grafana/loki` 7.3.0 → `grafana-community/loki` 22.8.4, the open-source line (Loki 3.7). The old one is now Enterprise-only.
  - Their values are adapted to the new majors.
- **Digests and checksums**: every digest or checksum that follows a changed version is re-taken from the upstream artifact, never typed in.
- **kube-bench follows its pin**: the binary is replaced when `global_bench_version` changes. Today a host that already has one keeps it forever, and the wipe is a `kubeadm reset` on the same host.
- **Ansible collections, within their major version**:
  - community.general 12.2.0 → 12.6.8;
  - ansible.posix 2.1.0 → 2.2.2;
  - community.crypto 3.1.0 → 3.7.0;
  - kubernetes.core stays 6.4.0.
  - The CI fallback commits are updated to match.
- **Stale role defaults** that `group_vars` always override are aligned with the global values.
- The README's components table and `CHANGELOG/unreleased.md` are updated.

## Capabilities

### New Capabilities
- `component-versions`: which Kubernetes, runtime and add-on versions a cluster is built with. It covers:
  - the runtime following the Kubernetes minor;
  - every pinned component being tested by its upstream on that minor;
  - digests and checksums that match the upstream artifacts;
  - the kubeadm configuration API version;
  - pinned host binaries following their pin;
  - the observability charts' source repository.

### Modified Capabilities
None. Grafana's single-volume rollout, the node_exporter drm collector, tracing, the log pipeline and the rest keep their requirements; only their versions and chart sources change.

## Impact

- Branch: `feat/kubernetes-1.36`.
- Files:
  - `ansible/group_vars/all/global` and the role defaults, `vars` and tasks of `k8s`, `crio`, `cni`, `cert_manager`, `ingress`, `backup`, `bench`, `logcollect`, `monitoring`, `reloader`, `reflector`, `csr_approver`, `gitops`, `tracing`, `kube_ovn`, `csi` and `postinstall`;
  - the kubeadm templates;
  - `ansible/requirements.yml`, `.github/scripts/install-collections.sh`;
  - `README.md`, `CHANGELOG/unreleased.md`.
- Live effect: only at the next install. The cluster is rebuilt from scratch, so no running object is upgraded or migrated.
- Out of scope, for follow-ups:
  - Kubernetes 1.37 or 1.38 and the matching cri-o (waiting for Cilium 1.21, cri-o 1.38 and KubeVirt);
  - Velero 1.19 (waiting for its chart);
  - kubernetes.core 7 and community.general 14 (major releases).

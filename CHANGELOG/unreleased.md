# Unreleased

## Changes by Kind

### Improvement

- Kubernetes 1.36.8 and cri-o 1.36, for new installs: a running 1.35 cluster is rebuilt (`kubeadm reset`, then `deploy-to-baremetal`), not replayed, since the packages would move without `kubeadm upgrade`.
- kubeadm configuration moves to `kubeadm.k8s.io/v1beta4` (`v1beta3` is gone in 1.37); the API server audit settings are read back in either shape.
- Every pinned component moves to its latest release supported on 1.36: Cilium 1.20.6, cert-manager v1.22.0, Traefik 3.8.3 (chart 43.4.0), Prometheus 3.17.0 (chart 31.3.4), Grafana 13.4.1 (chart 15.9.0), Loki 3.7.11 (chart 22.8.4), Fluent Bit 5.2.2, Tempo 3.1.2, OpenTelemetry collector 0.167.0 and operator 0.165.0, Velero 1.18.5 with the AWS plugin v1.14.5, Argo CD 3.6.7, CloudNativePG 1.31.0, Reloader 1.4.25, Reflector 10.0.81, kubelet-csr-approver 1.3.0, Kube-OVN 1.17.6, local-path v0.0.39, metrics-server v0.9.2, Calico v3.33.1, Flannel v0.29.0, Gatekeeper 3.24.0.
- Grafana and Loki come from the grafana-community chart repository, their maintained home; Loki runs in the chart's Monolithic mode.
- kube-bench 0.17.0 runs the CIS 2.0 benchmark, the one it maps to current Kubernetes releases.
- Ansible collections: community.general 12.6.8, ansible.posix 2.2.2, community.crypto 3.7.0.

### Bug Fix

- cert-manager now follows `global_cert_manager_version`: a role variable pinned it to v1.12.3 whatever the group variables said.
- kube-bench is replaced when its version differs from the pin (it was installed once and never updated), its archive is checked against a pinned sha256, and its checks live in root-owned `/usr/local/share/kube-bench`; it is no longer downloaded and extracted into the home directory on every run.
- The Velero CLI follows its pin too, from a checksum-pinned archive, instead of keeping the first version ever installed.
- cri-o is installed at its pinned minor (it kept whatever version a reused host held), and a cri-o stream other than the Kubernetes minor is refused.
- Helm chart repository indexes are refreshed before each install, so a reused host finds newly pinned chart versions.
- Velero's server runs the pinned version instead of the chart's default, and the frozen `bitnamilegacy/kubectl` image override is gone.

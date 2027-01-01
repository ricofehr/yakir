# component-versions Specification

## Purpose
Defines which Kubernetes, container runtime and add-on versions a yakir cluster is built with, and
how those pins stay consistent, supported and reproducible from one install to the next.

## Requirements

### Requirement: The cluster runs the pinned Kubernetes patch release
A deployment SHALL install kubeadm, kubelet and kubectl at exactly the pinned Kubernetes patch
release, from the pkgs.k8s.io repository of that release's minor. The repository's signing key
SHALL be accepted only with its pinned fingerprint.

#### Scenario: Fresh install
- **WHEN** a cluster is built with Kubernetes pinned at 1.36.8
- **THEN** every node runs kubelet 1.36.8, the API server reports v1.36.8, and the packages come from the `v1.36` repository

#### Scenario: Repository key with another fingerprint
- **WHEN** the repository serves a signing key whose fingerprint differs from the pinned one
- **THEN** the run fails before any package source is added

### Requirement: The container runtime follows the Kubernetes minor
cri-o SHALL be installed from the stable repository of the same minor version as the pinned
Kubernetes release. It SHALL never come from a prerelease or development repository.

#### Scenario: Runtime minor matches
- **WHEN** Kubernetes is pinned at 1.36.8
- **THEN** every node's cri-o is a 1.36 release taken from the `stable:/v1.36` repository

### Requirement: Every pinned component supports the cluster's Kubernetes minor
Every chart, manifest, operator and binary the deployment installs SHALL be pinned at a release
whose upstream tests or lists the pinned Kubernetes minor, in its support matrix, release notes or
CI, or, when the project publishes none, whose chart `kubeVersion` covers it. A component with no
such release SHALL keep its pin, and the Kubernetes minor SHALL NOT be raised past it.

#### Scenario: Chart constraint
- **WHEN** a pinned chart declares a `kubeVersion` constraint
- **THEN** the pinned Kubernetes release satisfies it

#### Scenario: Support matrix stops below a minor
- **WHEN** a component's support matrix for its latest release lists Kubernetes up to 1.36
- **THEN** the cluster is pinned at a 1.36 release or older

#### Scenario: Component lags a new Kubernetes minor
- **WHEN** a component the deployment installs has no release supporting a newer Kubernetes minor
- **THEN** the cluster stays on the newest minor that component supports

### Requirement: Kubeadm configuration uses an API version kubeadm accepts
The kubeadm init, cluster and join configurations SHALL be written in `kubeadm.k8s.io/v1beta4`,
with each component's extra arguments as a list of name and value pairs.

#### Scenario: Control plane initialised
- **WHEN** the first manager runs `kubeadm init` with the rendered configuration
- **THEN** kubeadm accepts it, and the API server, controller manager, scheduler and etcd run with the extra arguments it lists

#### Scenario: Node joins
- **WHEN** a manager or a worker runs `kubeadm join` with the rendered join configuration
- **THEN** kubeadm accepts it and the node joins the cluster

### Requirement: Digests and checksums match the pinned upstream release
Every image digest, chart archive checksum and manifest checksum the deployment pins SHALL be the
one the upstream release publishes for the pinned version. When a version changes, its digest and
checksum SHALL change in the same commit. A download that does not match SHALL be refused before
anything is applied.

#### Scenario: Version bumped with its checksum
- **WHEN** a component pinned by checksum or digest moves to a new version
- **THEN** the pinned checksum or digest is the one computed from that version's upstream artifact

#### Scenario: Artifact does not match
- **WHEN** a downloaded chart archive or manifest has a checksum other than the pinned one
- **THEN** the run fails for that component and nothing of it is applied

### Requirement: Pinned host binaries follow their pin
A binary the deployment installs on a host from a pinned release SHALL be replaced when its pin
changes, and left alone when the installed one is already the pinned version.

#### Scenario: Pin raised
- **WHEN** a host holds kube-bench 0.15.0 and the pin is 0.17.0
- **THEN** the run installs kube-bench 0.17.0 in its place

#### Scenario: Pin unchanged
- **WHEN** the host already holds the pinned kube-bench version
- **THEN** the run reports no change for the binary

### Requirement: The CIS benchmark is one the pinned kube-bench offers
kube-bench SHALL run a benchmark that the pinned kube-bench release ships, and that is its newest
generic Kubernetes benchmark at or below the cluster's minor.

#### Scenario: Benchmark run
- **WHEN** the bench role runs on a 1.36 cluster with kube-bench 0.17.0
- **THEN** it runs the `cis-2.0` benchmark and reports its failed checks and totals

### Requirement: Observability charts come from their maintained repository
Grafana, Loki and Tempo SHALL be installed from the repository their maintainers publish the
open-source chart in, never from a repository that marks the chart deprecated or keeps it for an
enterprise edition only.

#### Scenario: Chart sources
- **WHEN** the monitoring, log collection and tracing roles install their charts
- **THEN** Grafana, Loki and Tempo come from the grafana-community chart repository

# Spec Delta

## Purpose

Makes every kube-apiserver keep an audit trail of who did what through the API, at a level that
never stores secret values, ships it to Loki and Falco, and satisfies the CIS audit-log checks.

## ADDED Requirements

### Requirement: Every kube-apiserver writes an audit log
Every kube-apiserver SHALL run with an audit policy file and write its audit log under
`/var/log/kubernetes/audit/` on its host, keeping logs 30 days, at most 10 backups, each at
most 100 MB.

#### Scenario: Flags on a manager
- **WHEN** the kube-apiserver static manifest on any manager is inspected
- **THEN** it sets `--audit-policy-file`, `--audit-log-path`, `--audit-log-maxage=30`, `--audit-log-maxbackup=10` and `--audit-log-maxsize=100`

#### Scenario: Events are written
- **WHEN** a user lists pods through the API
- **THEN** an event naming that user, verb and resource is appended to the manager's audit log

### Requirement: The audit policy never records secret values
The audit policy SHALL record Secrets, ConfigMaps, TokenReviews and service-account token
requests at Metadata level only, so neither their request nor their response bodies are ever
written.

#### Scenario: A Secret is read
- **WHEN** a client gets a Secret
- **THEN** the audit event names the client, the Secret and the verb, and carries no `requestObject` or `responseObject`

### Requirement: RBAC changes are recorded in full
The audit policy SHALL record create, update, patch and delete requests on
`rbac.authorization.k8s.io` resources at RequestResponse level.

#### Scenario: A binding is created
- **WHEN** a user creates a ClusterRoleBinding
- **THEN** its audit event carries the binding as `requestObject` and `responseObject`

### Requirement: Noisy read-only system traffic is not recorded
The audit policy SHALL NOT record:
- health, readiness, version and metrics endpoints;
- read-only requests (`get`, `list`, `watch`) from the control-plane components, the nodes and
  kube-proxy;
- lease renewals;
- events.

Every other request SHALL be recorded at Metadata level, and no event SHALL be recorded for the
`RequestReceived` stage.

#### Scenario: A node watches its pods
- **WHEN** a kubelet watches the pods bound to its node
- **THEN** no audit event is recorded for that watch

#### Scenario: Default level
- **WHEN** a user deletes a Deployment
- **THEN** a Metadata-level event is recorded at stage `ResponseComplete`

### Requirement: Audit events are sent to Falco without blocking the API
Every kube-apiserver SHALL also send its audit events to the Falco k8saudit source on its own
node's loopback, in batch mode. An unreachable Falco SHALL NOT fail, block or slow API requests.

#### Scenario: Falco down
- **WHEN** the Falco k8saudit pod on a manager is not running
- **THEN** API requests keep succeeding with normal latency, and the audit log file still receives every event

### Requirement: A new control plane starts with auditing on
A cluster built from scratch SHALL have auditing on from its first kube-apiserver start, on
the first manager and on every manager that joins.

#### Scenario: A fresh cluster
- **WHEN** a three-manager cluster is deployed from scratch
- **THEN** every manager's kube-apiserver writes an audit log from its first start

### Requirement: A running control plane takes auditing one manager at a time
On a running cluster, a replay SHALL enable or update auditing on each manager in turn,
restarting that manager's kube-apiserver at most once. It SHALL wait until that kube-apiserver
is healthy again before moving to the next manager. It SHALL record the settings in kubeadm's
cluster configuration, so a later `kubeadm upgrade` keeps them. A replay with nothing to change
SHALL NOT restart any kube-apiserver.

#### Scenario: First replay on a running cluster
- **WHEN** the `apiserver-audit` tag is replayed on a cluster without auditing
- **THEN** each kube-apiserver restarts once, one after the other, and the next manager starts only once the previous one answers `/readyz`

#### Scenario: kubeadm keeps it
- **WHEN** `kubeadm-config` is read after the replay
- **THEN** its ClusterConfiguration holds the audit flags and volumes

#### Scenario: Second replay
- **WHEN** the same tag is replayed again with no change
- **THEN** no task reports a change and no kube-apiserver restarts

#### Scenario: The policy changes
- **WHEN** a replay installs a changed audit policy
- **THEN** each kube-apiserver restarts once, one manager at a time, and runs the new policy

### Requirement: The API audit log reaches Loki
The cluster's log pipeline SHALL ship every manager's API audit log to Loki with the labels
`job=kube-audit` and the node's name, one JSON event per line.

#### Scenario: Query an exec
- **WHEN** a user ran `kubectl exec` a minute ago
- **THEN** `{job="kube-audit"} | json | objectRef_subresource="exec"` in Loki returns that event

### Requirement: kube-bench checks the configured CIS version and passes the audit-log checks
kube-bench SHALL run the CIS benchmark version set in the global variables. On a deployed
cluster, its kube-apiserver checks for the audit log path, the maximum age, the maximum backups
and the maximum size SHALL pass.

#### Scenario: Audit checks
- **WHEN** the `bench` tag runs on a cluster after this change
- **THEN** the report names the global CIS version and every kube-apiserver audit-log check is `[PASS]`

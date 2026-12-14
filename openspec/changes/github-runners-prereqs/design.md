# Design

## Context

The GitOps repository's `github-actions-runners` change (its `design.md`, decisions 3 to 8)
places:

- **the ARC controller and its listeners** in `arc-system`;
- **the scale sets (ten in that change), their runner pods and the GitHub App Secret** in `ai-gh-runners`,
  where no workflow holds any right;
- **each repository's job pods** (a job's `container:`, its `services:` and `docker://`
  steps) in `ai-gh-jobs-<repository>`.

Each repository's runner runs as `ai-gh-runners:github-runner-<repository>`, and is bound
only in its own job namespace. There it holds what runner-container-hooks needs: pods,
`pods/exec`, `pods/log`, and secrets. That repository renders the service accounts, Roles,
RoleBindings and NetworkPolicies. It cannot render `Secret`, `ResourceQuota` or `LimitRange`
(the root project denies them), and it must not own the namespaces.

A runner's token can create pods in its job namespace. So whatever bounds a job pod must
hold on every pod created there, whoever creates it: a Job, or any other controller, creates
pods under its own identity.

## Goals / Non-Goals

**Goals:**
- What the runners design asks of yakir, behind one switch, off by default.
- Server-side guards that do not depend on the GitOps repository rendering its pod template
  correctly.

**Non-Goals:**
- Anything ARC renders: CRDs, the controller, scale sets, RBAC, NetworkPolicies.
- A policy in `ai-gh-runners` or `arc-system`. No workflow can create anything there.
- Removing objects when the runners are switched off. The role never deletes what it
  created; the README lists the revert steps.

## Decisions

### 1. The switch is the four flags

- `gitops_github_runners_app_id`, `gitops_github_runners_app_installation_id` and
  `gitops_github_runners_app_key_file` default to `""`, `gitops_github_runners_repos` to `[]`.
- `gitops_github_runners_enabled` is derived: true when the App ID is set.
- The role's first task asserts that the four are all set or all empty, naming the missing
  ones, so a playbook run without the scripts cannot half-enable the runners, and fails
  before the role changes anything.
- The scripts check the same rule before anything runs. They also require `--gitops-repo`,
  without which the gitops role is skipped, check that the key file is readable, and make
  its path absolute (ansible runs from `ansible/`, where a relative path would be looked up in
  the role's directories). Only the path travels as an extra var; the role reads the file on
  the controller with `lookup('file', …)`, as it already does for `--gitops-ssh-key`.
- `--github-runners-repos` is passed as a JSON extra var. Each name is checked against a DNS
  label of at most 52 characters (the namespace name adds 11), which also keeps it free of
  anything the JSON would need to escape.

*Alternative: a separate `--github-runners` switch.* It is one more flag that means nothing
without the others. Rejected.

### 2. Destinations, not whitelisted Namespaces (owner's decision)

- The runner namespaces join `gitops_project_destinations` under the switch. They do not join
  `gitops_project_namespaces`, whose entries are also whitelisted as Namespace names.
- The GitOps repository renders no Namespace for them and uses no `CreateNamespace`, so a
  destination is all Argo CD needs.
- Whitelisting the names would let a commit relabel a job namespace to Pod Security
  `privileged`.
- This follows `gcloud-console`. It is not a boundary against the GitOps repository itself:
  its project already admits ClusterRoleBindings and admission policies, so write access to
  it is as good as cluster admin. The guards of this change are against workflow code.

### 3. One list of repositories, policies on the prefix

- `gitops_github_runners_repos` holds the repository names, given by `--github-runners-repos`.
  It is empty by default: the names of an installation's repositories (some private) do not
  belong in this public repository. From it:
  - `gitops_github_runners_job_namespaces` is `ai-gh-jobs-<name>` for each name;
  - `gitops_github_runners_namespaces` is `arc-system`, `ai-gh-runners` and the job namespaces.
- The namespaces, the project destinations and the bounds follow the list. The two policies do
  not: their `matchConditions` is `request.namespace.startsWith("ai-gh-jobs-")`. A list would
  fail open when a repository is dropped from it while its namespace, and a RoleBinding the
  GitOps repository has not pruned yet, still exist. Only this role creates namespaces with that
  prefix (the project cannot), so the prefix selects nothing else.
- The prefix `ai-gh-jobs-` is a constant in `vars/main.yml`.
- **Adding a repository:** add it to the flag and run `gitops`, then the GitOps repository adds
  its scale set. **Removing one:** the other way round, then delete its namespace.

### 4. Two policies, one kind each

The role's existing convention is one kind per policy, so that every expression is
type-checked against that kind only and reports no typeChecking warning.

- **`github-jobs-pods`** applies to `pods`, operation CREATE. Pod specs are immutable in the
  fields it checks: `hostUsers`, `serviceAccountName`, `volumes` and `priority` are fixed
  after creation. `activeDeadlineSeconds` may only be lowered. Ephemeral containers cannot add
  volumes. There is no `matchConditions` on the user, so the Job controller, the hook and a
  human are judged alike. One validation per rule, each with its own message:
  - `object.spec.?hostUsers.orValue(true) == false`;
  - `object.spec.?serviceAccountName.orValue("default") == "github-runner-job"`;
  - `object.spec.?automountServiceAccountToken.orValue(true) == false`;
  - every volume uses one of the allowed sources: a chain of `has(v.<source>)` generated from
    the constant list `gitops_github_jobs_volume_sources`. The API already requires exactly one
    source per volume, so `has` of an allowed one excludes the rest;
  - every projected source is `configMap`, `secret` or `downwardAPI`. This covers "no projected
    service account token", and also refuses `podCertificate` and `clusterTrustBundle`, which
    no job needs. It is stricter than the request, at no cost to the hook;
  - only `cpu`, `memory` and `ephemeral-storage` in every container's and init container's
    requests and limits, and in pod-level resources, and no `resourceClaims`. A device plugin
    resource (KubeVirt's `kvm`, `tun`, `vhost-net` on a cluster with the cloud-in-k8s
    prerequisites) needs no host path, so Pod Security does not see it. Resource maps hold
    quantities, so they are read through `dyn()`, as in `factory-apps-quotas`;
  - no `Localhost` seccomp profile on the pod or any container: Pod Security baseline admits
    any profile file present on the node;
  - `object.spec.?priority.orValue(0) <= 0`. The Priority admission plugin (mutating) has
    already resolved `priorityClassName` to `spec.priority`, as in `factory-apps-pods`;
  - `object.spec.?activeDeadlineSeconds.orValue(0) > 0 && … <= variables.maxDeadline`.
    `gitops_github_jobs_max_deadline_seconds` is 21600 (a default).
- **`github-jobs-secrets`** applies to `secrets`, operation CREATE (the type of a Secret is
  immutable). It checks `object.?type.orValue("Opaque") != "kubernetes.io/service-account-token"`.
  The hook's own Secrets are Opaque.
- Both have `failurePolicy: Fail`, and bindings with `validationActions: ["Deny"]`.

*Alternative: key the policy on the runner's service account.* A Job's pods are created by
the Job controller and would pass. Rejected, as in the GitOps repository's review.

### 5. LimitRange and ResourceQuota per job namespace

- The values are two default dicts: `gitops_github_jobs_limits` (default, defaultRequest,
  max) and `gitops_github_jobs_quota`.
- One template renders both objects for a namespace. It is applied in a loop over the job
  namespaces.
- The quota caps `requests.cpu`, `limits.memory` and `requests.ephemeral-storage`, so every
  container must carry those values. The LimitRange supplies them to containers that do not,
  which includes service containers, whose resources the hook's template cannot name.
- **Side effect, accepted.** No default CPU limit is given and a CPU maximum is, so the API
  server defaults a container's CPU limit to the maximum (2). That limit is the same as the
  maximum, so it costs nothing.
- `persistentvolumeclaims: 0` backs the policy's volume rule: no PVC can exist to mount.
- Both objects are applied (`apply: true`), not merged, so a key dropped from the dicts in
  `group_vars` is dropped from the live object too.
- `limits.ephemeral-storage` (40Gi) caps the disk a namespace can write. With requests alone,
  many containers with tiny requests could each write up to the 10Gi maximum.
- `secrets` (32) caps the Secrets a workflow can create with its token. etcd's backend is
  2 GiB by default, and filling it stops every write in the cluster.

### 6. Where it runs

- `tasks/github_runners.yml` is imported from `main.yml` before the AppProject task. It holds
  the assert, then a block under `when: gitops_github_runners_enabled | bool`:
  - namespaces;
  - Secret;
  - the two policies;
  - the bounds.
- The policies are applied before the bounds and before any workload can exist: the GitOps
  repository's Applications only sync once the project admits the destinations, in the same
  run.

### 7. Verification on a live cluster

The offline checks run during development: ansible-lint, rendering the templates through
`ansible localhost -m template` or `ansible.builtin.template` in check mode, and the
script's flag checks. After the merge, the owner runs the live checks:

- **Server-side dry runs** (`kubectl create --dry-run=server`) as the admin user, one per
  refused rule, plus one admitted pod. The ServiceAccount admission plugin refuses a pod whose
  service account does not exist, so the admitted pod needs `github-runner-job`. That account
  exists once the GitOps repository has synced. Before then, a temporary one is created and
  deleted.
- **Through a Job.** A dry run never reaches the Job controller. A real Job with a
  non-compliant template is created in a job namespace, its `FailedCreate` event must carry
  the policy's message, and then it is deleted.
- **Priority.** `system-cluster-critical` and `system-node-critical` are refused. A positive
  custom class, created and deleted for the test, proves that it is the policy refusing and
  not only the Priority plugin's own restriction of `system-*` classes.

## Risks / Trade-offs

- **[A forgotten flag on a replay]** → The project drops the destinations. Argo CD stops
  syncing the runner Applications but deletes nothing. The README says to keep the flags in
  the wrapper, as for `--cloud-in-k8s`.
- **[The hook's pod spec changes in a later runner-container-hooks]** → A new volume type or
  projected source would be refused, and container jobs fail closed. That is the right way to
  fail. The policy message names the rule.
- **[A repository on the GitOps side but not in the list]** → It has no namespace and no
  project destination, so its scale set cannot run. A repository dropped from the list keeps
  the policies on its namespace, which match the prefix, until the namespace is deleted.
- **[Pods that never start]** → `activeDeadlineSeconds` counts from the pod's start, so a pod
  that never schedules (a scheduling gate, an unmatched node selector) holds its namespace's
  quota until deleted. It only hurts that repository's own jobs, which the quota already
  confines; the runner hook deletes the pods it creates.
- **[The key file is rotated]** → A replay with the flags rewrites the Secret. ARC reads it
  when the listener starts, so a rotation needs the listeners restarted (README).
- **[No PID limit on the node]** → Nothing in yakir sets the kubelet's `podPidsLimit`, so a
  fork bomb in a job pod can exhaust the host's process table. It is node configuration,
  outside the gitops role. Set it before the public repositories' workflows move onto the
  runners (it is already an open follow-up for bare metal).
- **[Quota too tight for a repository]** → The values are role defaults and can be overridden
  per cluster in `group_vars`. A pod over quota is refused with a clear message.

## Migration Plan

1. Merge. On the deploy host, add the four flags to the wrapper.
2. `deploy-yakir --ansible-tags gitops`, then run the checks of tasks group 7.
3. Merge the GitOps repository's `github-actions-runners` change.

**Rollback:**
- First remove the GitOps repository's runner Applications (scale sets, then controller),
  while the project still admits them, so ARC clears its finalizers.
- Run `gitops` without the four flags. The project drops the destinations.
- Delete the two policies and their bindings.
- Delete the runner namespaces. That removes the Secret, LimitRanges and quotas with them.

# Proposal

## Why

The GitOps repository is adding self-hosted GitHub Actions runners (ARC 0.15.1, one scale
set per repository). Its security design keeps the GitHub App key away from every workflow,
and gives each repository's jobs a namespace of their own. Some of what that design needs
cannot come from git. The project denies `Secret`, `ResourceQuota` and `LimitRange` to that
repository, and a namespace's Pod Security level must not be something a commit can change.
The guard on job pods also has to hold whoever creates the pod, the Job controller included.
So this role has to provide:

- the namespaces;
- the App credential;
- an admission policy on job pods;
- per-namespace resource bounds.

## What Changes

Everything is off unless the runners are enabled. Giving the four new flags together turns
them on. A cluster deployed without them is unchanged.

- **Flags.** `deploy-to-baremetal` and `deploy-to-libvirt` gain `--github-runners-app-id`,
  `--github-runners-app-installation-id`, `--github-runners-app-key-file` (a path on the
  controller, made absolute) and `--github-runners-repos` (the repositories with a scale set,
  comma separated). The scripts refuse a run that gives some of them but not all four, gives
  them without `--gitops-repo`, names a key file they cannot read, or names a repository that
  cannot be part of a namespace name. Only the path travels as an extra var, never the key.
- **Namespaces.** The gitops role creates `arc-system`, `ai-gh-runners` and one
  `ai-gh-jobs-<repository>` per entry of a new list variable (`gitops_github_runners_repos`,
  empty by default: which repositories an installation runs is not published here), all at
  Pod Security `baseline`. They become destinations of the root
  AppProject, but **not** whitelisted Namespace names. As with `gcloud-console`, the Namespace
  objects and their Pod Security level stay the role's.
- **App Secret.** The role creates `github-runners-app` (Opaque; keys `github_app_id`,
  `github_app_installation_id`, `github_app_private_key`) in `ai-gh-runners` only. It is
  idempotent, and `no_log` covers every task that carries the key.
- **Job pod policy.** The ValidatingAdmissionPolicy `github-jobs-pods` and its binding, with
  `failurePolicy: Fail`. It matches every namespace whose name starts with `ai-gh-jobs-`
  (listed or not, so a namespace left behind stays guarded) and applies to pod CREATE,
  whoever the requester is. It refuses a pod unless:
  - it has `hostUsers: false`;
  - it runs as `github-runner-job`, with `automountServiceAccountToken: false` and no
    projected service account token;
  - its resolved priority is not positive;
  - it has `activeDeadlineSeconds` set and no more than 21600;
  - its volumes are only `emptyDir`, `configMap`, `secret`, `downwardAPI` and `projected`.
    Projected sources are limited to `configMap`, `secret` and `downwardAPI`;
  - it requests only `cpu`, `memory` and `ephemeral-storage` (no device plugin resource such as
    KubeVirt's `kvm`, no hugepages, no resource claim);
  - neither the pod nor a container uses a `Localhost` seccomp profile.
- **Token Secret policy.** A second policy, `github-jobs-secrets`, on the same namespaces,
  refuses to create a Secret of type `kubernetes.io/service-account-token`. Each policy matches
  one kind, so the type checker has nothing to warn about.
- **Bounds in each job namespace.**
  - LimitRange `github-jobs-limits`:
    - default container requests 100m CPU and 128Mi memory;
    - default memory limit 1Gi;
    - ephemeral-storage defaults of 256Mi requested and 2Gi limit;
    - per-container maximums of 2 CPU, 4Gi memory and 10Gi ephemeral-storage.
  - ResourceQuota `github-jobs-quota`: 8 pods, `requests.cpu` 4, `requests.memory` 8Gi,
    `limits.memory` 16Gi, `requests.ephemeral-storage` 20Gi, `persistentvolumeclaims` 0.
    Added after the security review: `limits.ephemeral-storage` 40Gi (so many containers with
    tiny requests cannot each write up to the per-container maximum) and `secrets` 32 (so a
    workflow cannot fill etcd with the Secrets its token may create).
- **Docs.** The README covers the flags, the Secret, the namespaces, both policies and the
  bounds, how to apply them, and how to revert. The CHANGELOG gets an entry.

Nothing is removed and nothing is **BREAKING**.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `factory-bootstrap`: the role gains the runner namespaces as project destinations, the
  App Secret, the job-namespace admission policies and the per-namespace bounds.
- `deploy-tooling`: both deploy scripts gain the four runner flags and their all-or-none
  check.

## Impact

- Branch: `feat/github-runners-prereqs`.
- Changed:
  - `ansible/roles/gitops/defaults/main.yml`, `vars/main.yml`, `tasks/main.yml`;
  - new `ansible/roles/gitops/tasks/github_runners.yml`;
  - new templates `github-jobs-pods-policy.yml.j2`, `github-jobs-secrets-policy.yml.j2`,
    `github-jobs-bounds.yml.j2`;
  - `deploy-to-baremetal`, `deploy-to-libvirt`, `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
- `app-project.yml.j2` is not edited. It already loops over `gitops_project_destinations`.
- No new dependency or collection.
- **On the live bare-metal cluster**, the owner replays the `gitops` tag once with the four
  flags, listing the ten repositories of the GitOps repository's change. It creates 12
  namespaces, one Secret, two policies with their bindings, and ten LimitRanges and ten
  ResourceQuotas, and adds 12 project destinations. Nothing restarts.
- **The flags are permanent, like `--cloud-in-k8s`.** A later `gitops` run without them drops
  the runner destinations from the project, and the GitOps repository's runner Applications are
  then refused. Nothing gets deleted.
- **Order of delivery.** This change is merged and applied before the GitOps repository's
  `github-actions-runners` change is merged. In the other order, its Applications are refused
  by the project and the scale sets wait for a Secret that does not exist.

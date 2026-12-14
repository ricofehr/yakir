# Tasks

Every Ansible check below runs from `ansible/` (`cd ansible && ansible-lint`), as `CLAUDE.md`
requires. Groups 1 to 6 apply nothing to a cluster. Group 7 belongs to the owner, on the live
cluster, after the merge. Its boxes stay unticked until then, on purpose.

## 1. Variables and the switch

- [x] 1.1 In `ansible/roles/gitops/defaults/main.yml`, add a commented block after the cloud console variables:
  - `gitops_github_runners_repos`, empty (`[]`): the names come from `--github-runners-repos`, never from this public repository;
  - `gitops_github_runners_app_id`, `gitops_github_runners_app_installation_id` and `gitops_github_runners_app_key_file`, all `""`;
  - `gitops_github_runners_enabled`, derived from the App ID being set;
  - `gitops_github_runners_controller_namespace: "arc-system"` and `gitops_github_runners_namespace: "ai-gh-runners"`;
  - `gitops_github_runners_job_namespaces` and `gitops_github_runners_namespaces`, derived;
  - `gitops_github_jobs_max_deadline_seconds: 21600`;
  - `gitops_github_jobs_limits` and `gitops_github_jobs_quota` (design, decision 5).

  Then add `gitops_github_runners_namespaces` to `gitops_project_destinations` under the switch. Do not add it to `gitops_project_namespaces`.

  Verify by rendering `app-project.yml.j2` with the defaults and with the four values set. With the defaults, no runner name appears. With them set, the diff is exactly 12 destinations.
- [x] 1.2 In `ansible/roles/gitops/vars/main.yml`, add the constants:
  - `gitops_github_runners_app_secret: "github-runners-app"`, with a comment saying that the name and keys are the contract with the GitOps repository's `charts/github-runners`;
  - `gitops_github_jobs_namespace_prefix: "ai-gh-jobs-"`;
  - `gitops_github_jobs_service_account: "github-runner-job"`;
  - `gitops_github_jobs_volume_sources`;
  - `gitops_github_jobs_projected_sources`.

  Verify that `ansible-lint` is clean.

## 2. Namespaces and the App Secret

- [x] 2.1 Create `ansible/roles/gitops/tasks/github_runners.yml`:
  - a block under `when: gitops_github_runners_enabled | bool` that creates the 12 namespaces at Pod Security `baseline`, in the same definition shape as the existing namespace tasks.

  Import it from `tasks/main.yml` just before "Deploy the ai-factory application project". The `ansible.builtin.assert` that the three App values and the repository list are all set or all empty is the first task of `tasks/main.yml`, so a partial set fails before the role changes anything; its `fail_msg` names the missing flags.

  Verify that `ansible-lint` is clean and that `ansible-playbook playbook.yml --list-tasks --tags gitops` against a sizing inventory lists the new tasks. Evaluate the assert with `ansible localhost -m debug` for none, one, and all three values set: expected pass, fail, pass.
- [x] 2.2 In the same block, add "Store the GitHub App credential of the runners": Secret `github-runners-app`, Opaque, in `ai-gh-runners`, written from `stringData` with the three keys, the private key read with `lookup('file', gitops_github_runners_app_key_file)`. Set `no_log: true`.

  Verify that `ansible-lint` is clean, and that no other task references the key variable.

## 3. Admission policies

- [x] 3.1 Create `ansible/roles/gitops/templates/github-jobs-pods-policy.yml.j2`. It holds the policy `github-jobs-pods`:
  - CREATE on `pods`;
  - `failurePolicy: Fail`;
  - `matchConditions` on `request.namespace.startsWith("ai-gh-jobs-")`, so every job namespace is guarded, listed or not;
  - a `variables` entry for the maximum deadline;
  - one validation and one message per rule of design decision 4, including the resource names and the Localhost seccomp rule added after the security review;
  - the volume and projected-source chains generated from the two constant lists.

  Its binding has `validationActions: ["Deny"]`. A header comment explains why the policy holds whoever the requester is.

  Verify by rendering the template with the role variables, checking that it parses as YAML, and checking it with `kubeconform -strict`. Then apply it to a local kube-apiserver (envtest binaries, no controller-manager) and run the dry-run scenarios of 7.3, 7.4 and 7.6 there: every expression evaluates without error. The typeChecking status needs the controller-manager, so it is read live, in 7.2.
- [x] 3.2 Create `ansible/roles/gitops/templates/github-jobs-secrets-policy.yml.j2`, with the policy `github-jobs-secrets` and its binding:
  - CREATE on `secrets`, with the same `matchConditions`;
  - one validation refusing type `kubernetes.io/service-account-token`.

  Verify it the same way as 3.1.
- [x] 3.3 In the block, apply both templates after the Secret ("Hold GitHub job pods to the runner hook's shape", "Refuse service account token Secrets in the GitHub job namespaces"). Verify that `ansible-lint` is clean.

## 4. Bounds per job namespace

- [x] 4.1 Create `ansible/roles/gitops/templates/github-jobs-bounds.yml.j2`, which renders for the loop item:
  - LimitRange `github-jobs-limits` (type `Container`; `default`, `defaultRequest` and `max` from `gitops_github_jobs_limits`);
  - ResourceQuota `github-jobs-quota` (`hard` from `gitops_github_jobs_quota`).

  Apply it in the block with `apply: true`, looping over `gitops_github_runners_job_namespaces`.

  Verify by rendering it for one namespace, checking it with kubeconform, and comparing the values with the spec requirements "Job containers get default and maximum resources" and "Job namespaces are capped by a quota".

## 5. Deploy scripts

- [x] 5.1 In `deploy-to-baremetal` and `deploy-to-libvirt`, make these changes, in each script's existing style:
  - declare and parse the four flags (`--github-runners-repos` included), and add them to the help text;
  - after the existing checks, refuse a run that gives some but not all four (say which are missing), names an unreadable key file, or names a repository that is not a DNS label of at most 52 characters; make the key file's path absolute with `realpath`;
  - also refuse the flags without `--gitops-repo`, since the gitops role would not run;
  - append `-e gitops_github_runners_app_id=…`, `-e gitops_github_runners_app_installation_id=…` `-e gitops_github_runners_app_key_file=…` and the repository list as a JSON extra var to `GITOPS_PARAMS`.

  Verify with `shellcheck -x deploy-to-libvirt deploy-to-baremetal deploy-lib.sh`, which must stay clean. Then check by hand that `--github-runners-app-id 1` alone and an unreadable key path both exit with the message, before any Terraform or Ansible call (run with `ANSIBLE_PATH` pointing at a stub, or read the code path).

## 6. Docs

- [x] 6.1 Update `README.md`:
  - add the four flags to the `deploy-to-libvirt` option listing, and add them to the "means what it means for `deploy-to-libvirt`" sentence;
  - in "GitOps and the AI factory", add a subsection "GitHub Actions runners" covering:
    - the switch, and that it is permanent;
    - the namespaces, and why they are destinations only;
    - the Secret and its keys;
    - both policies, rule by rule;
    - the LimitRange and the ResourceQuota;
    - how to apply it (`--ansible-tags gitops`, before the GitOps repository's change);
    - key rotation (restart the listeners);
    - revert steps (design, Rollback).

  Verify the names against `vars/main.yml` and `defaults/main.yml`, and grep the README diff for addresses, host names, home paths and IDs. There must be no hit.
- [x] 6.2 Add one entry under *Improvement* in `CHANGELOG/CHANGELOG-1.5.md`, in the file's style. Verify that it names the flags, the namespaces, the Secret and the policies, and no installation value.

## 7. Integration, and the live cluster

- [x] 7.1 Run:
  - `cd ansible && ansible-lint`;
  - the `lint` job's shellcheck and terraform commands from `CLAUDE.md`;
  - `openspec validate github-runners-prereqs --strict`.

  All must pass. Then scan the diff and this change folder for site data (lab addresses, host names, home paths, App IDs, key prefixes). There must be no hit.
- [x] 7.2 After the merge, on the live cluster (owner): add the four flags to the wrapper (`--github-runners-repos` listing the ten repositories of the GitOps repository's change) and run `--ansible-tags gitops`. Verify:
  - the 12 namespaces exist with `enforce=baseline`;
  - the AppProject lists them as destinations and whitelists none as a Namespace;
  - `github-runners-app` is in `ai-gh-runners` with the three keys, and in no other namespace;
  - wait a few seconds after the policies are created before the dry runs below: the API server loads a new policy asynchronously, and a dry run sent right away is admitted;
  - `kubectl get validatingadmissionpolicy github-jobs-pods github-jobs-secrets -o jsonpath='{.items[*].status.typeChecking}'` reports no warning;
  - a second replay reports no change on the tasks of this change.
- [x] 7.3 After the merge (owner): run server-side dry runs as the admin user in one job namespace, one per scenario of "Job pods are held to the runner hook's shape":
  - admitted, as `github-runner-job` (create it temporarily if the GitOps repository has not synced yet, then delete it);
  - refused, without `hostUsers: false`;
  - refused, as `default`;
  - refused, with the token automounted;
  - refused, with a projected `serviceAccountToken`;
  - refused, with each of `hostPath`, `persistentVolumeClaim`, `ephemeral`, `nfs`, `iscsi` and `csi`;
  - refused, without a deadline, and with 21601;
  - refused, with a `Localhost` seccomp profile on the pod, and on a container.

  The same refused pod in `ai-gh-runners` is not refused by this policy.
- [x] 7.4 After the merge (owner), check the priority rules:
  - `system-cluster-critical` and `system-node-critical` are refused in a job namespace;
  - a temporary PriorityClass of value 1000 is refused there with the policy's priority message;
  - delete the class afterwards.
- [x] 7.5 After the merge (owner), check the Job path: create a real Job whose template runs as `default`. Its `FailedCreate` event must carry the service-account message. Delete the Job.
- [x] 7.6 After the merge (owner), check the Secret policy and the bounds:
  - dry runs of a `kubernetes.io/service-account-token` Secret (refused) and an Opaque Secret (admitted);
  - a compliant pod with no resources comes back from `--dry-run=server -o yaml` with the LimitRange defaults;
  - a container asking for 3 CPU is refused;
  - a PersistentVolumeClaim is refused;
  - with 32 Secrets in the namespace, another Opaque Secret is refused by the quota.
- [x] 7.7 After the merge (owner), check the resource rule: a pod requesting `devices.kubevirt.io/kvm: 1`, and one requesting hugepages, are refused with the policy's resource message.

## Verification notes (development)

- Local kube-apiserver 1.37 (envtest; no controller-manager, so the quota status was patched in by hand and the `default` service account created by hand). Results:
  - admitted: the compliant pod, the same pod with an `emptyDir` volume, and one with a projected `configMap` + `downwardAPI` volume;
  - refused by `github-jobs-pods`, with the matching message: no `hostUsers: false`; the `default` account; token automounted; projected `serviceAccountToken`; projected `clusterTrustBundle`; `persistentVolumeClaim`, `ephemeral`, `nfs`, `iscsi` and `csi` volumes; no deadline; 21601; `system-cluster-critical`; `system-node-critical`; a class of value 1000;
  - `hostPath` is refused by Pod Security baseline first;
  - the same non-compliant pod in `ai-gh-runners` is admitted;
  - `github-jobs-secrets` refuses a `kubernetes.io/service-account-token` Secret and admits an Opaque one;
  - a container without resources gets cpu 100m / memory 128Mi / ephemeral 256Mi requested and cpu 2 / memory 1Gi / ephemeral 2Gi as limits;
  - a container asking for 3 CPU is refused (over the defaulted CPU limit of 2);
  - a PersistentVolumeClaim is refused by the quota.
- After the security review, the same server also showed:
  - refused with the resource message: `devices.kubevirt.io/kvm` in a container, `devices.kubevirt.io/tun` in an init container, hugepages in a container and at pod level, a `resourceClaims` entry;
  - admitted: explicit cpu/memory requests and limits, and pod-level cpu/memory;
  - an Opaque Secret is refused once the quota's 32 Secrets are used.
- Rendering with an extra repository adds it to the project's destinations; the namespace and bounds tasks loop over the same list.
- After the owner's answers to the review (repository list out of the defaults, LOW fixes):
  - the role's defaults name no repository; `--github-runners-repos a,b,c` reaches the playbook as the JSON list, a name like `Bad"x` is refused by the script, and so is the repository list alone or the App values without it, and a relative key path reaches the playbook as an absolute one;
  - the assert fails before any other task, naming the missing flags (`--github-runners-repos` among them);
  - on the local server, after the policies had loaded, every refused scenario above, plus `Localhost` seccomp on the pod and on a container, is refused both in a listed job namespace and in an `ai-gh-jobs-` namespace that is not in the list; the compliant pods are admitted; nothing is refused in `ai-gh-runners` (a first run sent right after creating the policies was admitted until they loaded).
- The Job path (7.5) needs the Job controller and stays a live check.
- `terraform` is not installed on the development host: `tofu fmt -check -recursive tf` passed instead, and no file under `tf/` changed.

## Live results (2026-12-14, bare-metal cluster)

- `--ansible-tags gitops` with the four flags: `failed=0`. Replay: the tasks of this change all `ok`; the only changes are the MinIO client tasks, which change on every run.
- 7.2:
  - the 12 namespaces at `baseline`, all 12 among the project's destinations, none whitelisted as a Namespace;
  - `github-runners-app` only in `ai-gh-runners`, Opaque, the three keys;
  - both policies at `observedGeneration` 1 with an empty `typeChecking` (no warning);
  - a LimitRange and a ResourceQuota in each of the ten job namespaces;
  - Argo CD apps unchanged (all Synced/Healthy).
  - The stored key is the key file without its trailing newline (Ansible's `file` lookup strips it); it parses as a private key.
- 7.3, 7.4, 7.7: every scenario gives the expected result in a job namespace, unless stated otherwise:
  - admitted: the compliant pod (with a temporary `github-runner-job`, since deleted), explicit resources, projected configMap + downwardAPI, pod-level cpu/memory, RuntimeDefault seccomp;
  - refused by `github-jobs-pods`, each with its own message: no `hostUsers: false`; the `default` account; token automounted; Localhost seccomp on the pod and on a container; no deadline; a deadline of 21601; a temporary class of value 1000 (since deleted); `system-cluster-critical`; `system-node-critical`; `devices.kubevirt.io/kvm`; a device in an init container; hugepages in a container and at pod level; a resource claim; `nfs`, `iscsi`, `csi`, `persistentVolumeClaim`, `ephemeral`, projected `serviceAccountToken` and `clusterTrustBundle` volumes;
  - refused by Pod Security baseline first: `hostPath`;
  - in `ai-gh-runners`, a pod running as `default` is admitted: the policy stays out of it.
- 7.5: a real Job running as `default` got `FailedCreate` with the service-account message, and no pod; the Job was deleted.
- 7.6:
  - a token Secret is refused, an Opaque one admitted;
  - a container without resources gets the LimitRange defaults;
  - a container requesting 3 CPU is refused: over the CPU limit of 2 it gets by default from the LimitRange maximum;
  - a PVC is refused by the quota;
  - after 32 Secrets, the 33rd is refused by the quota; the 32 test Secrets were deleted.

## Workflow follow-up

- The owner merges the GitOps repository's `github-actions-runners` change after 7.2 to 7.6, never an agent.
- The archive workflow archives this change once every box above is ticked.

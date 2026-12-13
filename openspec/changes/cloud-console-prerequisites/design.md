# Design

## Context

See `proposal.md` for the motivation. What the role does today, and what this design leans on:

- `ansible/roles/gitops/defaults/main.yml:48-50` builds `gitops_project_namespaces`, adding
  `gitops_cloud_in_k8s_namespace` when `gitops_cloud_in_k8s_enabled` is true (`:57-58`).
  `templates/app-project.yml.j2:17-29` loops over that list twice: once for the
  destinations (through `gitops_project_destinations`, `defaults/main.yml:79-80`) and once
  for the Namespace entries of the cluster-resource whitelist. The console's namespace must be
  a destination without being such an entry (the review of this change asked for it: a
  whitelisted Namespace can be relabelled or pruned from git, and this one holds a copy of the
  console's credential), so it is added to `gitops_project_destinations` only, as
  `gitops_watched_app_namespaces` already is. The template is not edited. The consequence for
  the GitOps repository: the console's Application must not ask Argo CD to create the
  namespace.
- `ansible/group_vars/leader/gitops:14` maps the role switch to `global_cloud_in_k8s_enabled`,
  which `--cloud-in-k8s` sets on both deploy scripts.
- `tasks/main.yml:116-128` creates the platform's namespace at Pod Security `baseline`, only
  with the switch on, because "Argo CD would create it with no Pod Security level at all".
- `tasks/main.yml:162-206` is the pattern for **one value in two namespaces**: look the
  LiteLLM master key up, generate it only when the stored Secret lacks the key, reuse it
  otherwise (both through `set_fact`, so the value is materialised once), then publish it in
  a loop over the consuming namespaces, "since a secretKeyRef cannot cross one".
- `tasks/main.yml:208-240` is the pattern for **a credential the consumer reads once**:
  Keycloak's bootstrap administrator is written only when none is stored, because
  "regenerating them on a replay would leave a password that no longer opens the realm".
- `vars/main.yml:16-22` holds the Secret names, with the note that names and keys "are fixed
  by" the charts of the GitOps repository: "they are the contract between the two".
- `vars/main.yml:59-64` denies `Secret` to the root project. The GitOps repository cannot
  render the two credentials even if it wanted to; they have to be created here.

The consumers, in the GitOps repository's `cloud-console-rollout` change: a realm
configuration Job in the identity namespace reads both Secrets as environment variables; the
console mounts the client secret as a file, from a Secret of its own namespace whose key the
console's chart defaults to `client-secret`.

## Goals / Non-Goals

**Goals:**

- Everything the console and the realm need from the cluster side exists after one replay of
  the `gitops` tag, and a second replay changes nothing.
- Names and keys are fixed here and documented as the contract, so the GitOps repository only
  references them.
- A cluster without the switch renders the same AppProject as today.

**Non-Goals:**

- Deploying the console, the realm or the platform upgrade: the GitOps repository does.
- A new command-line flag, or a switch separate from the platform's.
- Removing the cloud-in-k8s git repository from the project's sources (decision 5).
- Rotating either credential. Both are generated once; rotation is a manual, documented
  operation on the identity provider and is out of scope.

## Decisions

### 1. No new switch: the console rides on `gitops_cloud_in_k8s_enabled`

The console is the web front of the platform and is useless without it. One namespace
appended to the same conditional expression of `gitops_project_namespaces`, one namespace
task with the same `when`. A separate switch would need a flag on two deploy scripts, their
checks, the README and a `deploy-tooling` delta, to express a combination nobody runs (the
platform without its console costs an empty namespace).

*Alternative considered:* a role variable `gitops_cloud_console_enabled` following the global
switch. Rejected as a second name for the same fact; if the two ever diverge, that is the
change that should introduce it.

### 2. `gcloud-console` at Pod Security `restricted`, created by the role

- New default `gitops_cloud_console_namespace: "gcloud-console"`, next to
  `gitops_cloud_in_k8s_namespace`, with a comment on why the name avoids `cloud-`: the
  platform's controller creates and deletes `cloud-<project>` namespaces, and the project
  deliberately does not admit them (`defaults/main.yml:52-56`).
- A task after `tasks/main.yml:116-128`, same shape, `pod-security.kubernetes.io/enforce:
  restricted`, same `when`. The console's chart documents that its pod meets `restricted`;
  the namespace holds nothing else but cert-manager's HTTP-01 solver pod while a certificate
  is being issued (see Risks).
- It is not added to `gitops_app_namespaces`: that list is created at `baseline`
  unconditionally (`tasks/main.yml:100-112`).

*Alternative considered:* letting Argo CD create it (`CreateNamespace=true`). Rejected for the
reason the role already gives for the platform's namespace: no Pod Security label, and the
Secret must exist before the first sync anyway.

### 3. `cloud-portal-oidc` / `client-secret`: the master-key pattern, in two namespaces

- `vars/main.yml`: `gitops_cloud_portal_oidc_secret: "cloud-portal-oidc"`, under the
  existing "names and keys are the contract" comment, extended to name the two charts that
  read it.
- Tasks, placed after the Keycloak administrator block (`tasks/main.yml:208-240`), copying
  `:162-206` task for task: look up in the identity namespace; `set_fact` a generated value
  (`community.general.random_string`, 48 characters, `special=false`) when the key is absent;
  `set_fact` the decoded stored value when present; publish in a loop over
  `[gitops_identity_namespace] + ([gitops_cloud_console_namespace] if the switch is on)`.
  Every task `no_log: true`.
- The name is the one the console's upstream documentation uses; the key is its chart's
  default, so the GitOps repository sets the Secret's name and nothing else. The same name
  and key in both namespaces keeps one variable and one loop.
- The identity-namespace copy is written **whatever the switch**: the GitOps repository has
  no per-cluster switch, its realm configuration Job runs wherever Keycloak does, and a
  missing Secret would hold that Job's pod in `CreateContainerConfigError`. This is the
  reasoning of `tasks/main.yml:261-263` for the local model credentials.
- Publishing on every run with the reused value is what makes "switch turned on later"
  converge: the console namespace receives the value the realm already knows.

*Alternative considered:* reflector, which the cluster runs, mirroring one Secret. Rejected:
the role already has a two-namespace pattern without a runtime dependency, and a mirrored
Secret appears only after reflector reconciles, which is one more thing to wait for.

### 4. `cloud-realm-admin` / `username`, `password`: the bootstrap-administrator pattern

- `vars/main.yml`: `gitops_cloud_realm_admin_secret: "cloud-realm-admin"`.
  `defaults/main.yml`: `gitops_cloud_realm_admin_user: "cloud-admin"`, next to
  `gitops_keycloak_admin_user` (`:143`), overridable like it.
- Tasks copying `tasks/main.yml:208-240`: look up, note whether `password` is stored, create
  only when it is not (32 characters, `special=false`), `no_log: true`.
- Keys mirror `keycloak-admin` (`username`, `password`), which the same chart of the GitOps
  repository already reads.
- Written whatever the switch, for the reason given in decision 3.
- It is an *initial* password: the GitOps repository's realm configuration applies it only
  when it creates the account and asks for a new one at first sign-in. After that the Secret
  no longer opens anything, which the README says in so many words.

### 5. The cloud-in-k8s git source stays for now

`gitops_project_source_repos` (`defaults/main.yml:66-69`) keeps
`gitops_cloud_in_k8s_repo_url`. This change is applied **before** the GitOps repository
converts its Application from that repository to a chart of its own. Removing the source in
the same replay would leave the live Application refused by the project until the other
change merges: nothing would be deleted, but the platform would be unreconciled for as long
as that takes. Keeping it costs nothing meanwhile.

Once the platform runs from the GitOps repository's chart, the source is dead weight and the
sentence "write access to that repository is as sensitive as write access to the ai-factory
one" (`defaults/main.yml:59-65`) stops being true. A follow-up change removes the variable,
the conditional, the requirement "The root project admits the cloud-in-k8s repository as a
source on request" and the README paragraph. It is listed under *Workflow follow-up* in
`tasks.md`.

Argo CD needs nothing for the new arrangement: the charts are then OCI dependencies of a
chart in the GitOps repository, resolved by the repo server from a public registry, and
`sourceRepos` only governs the sources of Applications. The GitOps repository already has a
wrapper with an OCI dependency deployed this way.

*Alternatives considered:* (a) remove the source here and accept the window; rejected, the
order of delivery is fixed and makes the window certain. (b) Have the role read the live
Application and keep the source only while it still points there; rejected as cluster-state
logic kept forever for a one-time move.

### 6. Verification: render both ways, evaluate the conditions, no new harness

The archived `cloud-in-k8s-prerequisites` change verified the project by rendering
`app-project.yml.j2` with and without the switch and reading the diff; this change does the
same. The Secret tasks are verified by `ansible-lint` and by evaluating their conditions and
the namespace list for the three cases of the spec (nothing stored, stored, stored with the
switch turned on) with `ansible localhost -m debug`. A committed test directory, as `cni`,
`multus` and `virtualization` have, is not warranted for two copies of patterns already in
the role.

## Risks / Trade-offs

- **[Risk] cert-manager's HTTP-01 solver pod must pass `restricted` in `gcloud-console`.**
  It is created in the namespace of the Certificate. The role pins cert-manager at a release
  whose solver pods are believed to meet `restricted`; this was not verified against the
  cluster. → *Mitigation:* task 1.4 reads the solver's security context in the source, and the owner's live check confirms it with a server-side dry run of a solver-shaped
  pod before the GitOps change is merged; the fallback is `baseline`, one word in one task,
  with the spec scenario updated in the same commit.
- **[Risk] The administrator's Secret outlives its usefulness.** After the first sign-in the
  stored password is stale by design. → *Mitigation:* README says so, and says that deleting
  the Secret makes the next replay generate a new one that the realm will ignore for an
  existing account.
- **[Risk] A rebuilt cluster with a restored Keycloak database.** New Secrets are generated,
  the restored realm holds the old client secret. → *Mitigation:* the GitOps repository's
  realm configuration writes the client secret from the Secret on its next run (clients are
  managed, unlike the account's password); the README notes the administrator's password is
  then whatever it was before the rebuild.
- **[Trade-off] Two unread Secrets on a cluster without the switch.** Accepted, to keep the
  GitOps repository free of a per-cluster condition.
- **[Trade-off] One more destination widens the project.** As `defaults/main.yml:44-47`
  warns, a destination is a namespace the GitOps repository can write every non-denied kind
  into. `restricted` bounds what its pods can do there.

## Migration Plan

1. Merge this change. The owner replays the role on the live cluster with the switch on:
   `--ansible-tags gitops` on the deploy script used for that cluster.
2. Check, before the GitOps repository's change is merged (tasks 4.2 to 4.4): the namespace
   and its label, the project's destinations, the three Secret objects, equal client secrets
   in both namespaces (compared by hash, never printed), and a second replay reporting no
   change on the new tasks.
3. The GitOps repository's `cloud-console-rollout` change is merged by the owner.
4. Follow-up change in this repository: drop the cloud-in-k8s git source (decision 5).

**Rollback** (before step 3): delete the namespace `gcloud-console` and the Secrets
`cloud-portal-oidc` and `cloud-realm-admin`, revert the commit, replay the `gitops` tag. After
step 3, remove the console from the GitOps repository first.

## Open Questions

None that change the specs or the tasks.

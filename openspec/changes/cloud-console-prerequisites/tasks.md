# Tasks

Every Ansible check below runs from `ansible/` (`cd ansible && ansible-lint`), as `CLAUDE.md`
requires. No task of groups 1 to 3 applies anything to a cluster. Group 4 is the owner's, on
the live cluster, after the merge: its boxes stay unticked until then, on purpose.

## 1. Console namespace and AppProject destination

- [x] 1.1 In `ansible/roles/gitops/defaults/main.yml`, add `gitops_cloud_console_namespace: "gcloud-console"` after `gitops_cloud_in_k8s_namespace` (line 58), with a comment on the `cloud-` prefix being the platform's own, and add it to `gitops_project_destinations` under the existing `gitops_cloud_in_k8s_enabled` condition, not to `gitops_project_namespaces`: a destination, never a whitelisted Namespace. Verify by rendering `templates/app-project.yml.j2` with the role defaults and with `-e gitops_cloud_in_k8s_enabled=true` (passed as a string, as the deploy scripts do): with the defaults `gcloud-console` appears nowhere; with the switch the diff against `main`'s rendering is exactly one destination and one Namespace whitelist entry.
- [x] 1.2 In `ansible/roles/gitops/tasks/main.yml`, after the task creating the platform's namespace (lines 116-128), add "Create the cloud console's namespace at Pod Security restricted": same definition shape, `pod-security.kubernetes.io/enforce: restricted`, `when: gitops_cloud_in_k8s_enabled | bool`, with a one-line comment on why the role and not Argo CD creates it. Verify `ansible-lint` is clean and `ansible-playbook playbook.yml --list-tasks --tags gitops` against a sizing inventory lists the task.
- [x] 1.3 `README.md`, "What the root project is allowed to do" (the `--cloud-in-k8s` paragraph, line 840): add the second destination, its `restricted` level, why its name is not `cloud-…`, and that the git source of the platform's chart stays until the GitOps repository no longer uses it. Verify the paragraph against the project rendered in 1.1 and, with `grep`, that it adds no domain, host name or address.
- [x] 1.4 Check that cert-manager's HTTP-01 solver pod is admitted at `restricted`: read the solver pod's security context at the release pinned by `global_cert_manager_version` (upstream source or `helm template` of that release) and compare it with the `restricted` profile's requirements. Verify by writing the outcome in the pull request description; if a field is missing, switch 1.2 and the spec scenario to `baseline` in the same commit and say so in the README paragraph of 1.3.

## 2. OIDC client secret of the console

- [x] 2.1 In `ansible/roles/gitops/vars/main.yml`, add `gitops_cloud_portal_oidc_secret: "cloud-portal-oidc"` and extend the "names and keys are the contract" comment (lines 19-20) to name the GitOps repository's `charts/keycloak` and `charts/cloud-portal` and the key `client-secret`. Verify `ansible-lint` is clean.
- [x] 2.2 In `ansible/roles/gitops/tasks/main.yml`, after the Keycloak bootstrap administrator block (lines 208-240), add the four tasks of the master-key pattern (lines 162-206) for the client secret: look up in `gitops_identity_namespace`; generate 48 characters without specials when `client-secret` is not stored; reuse the decoded value when it is; publish to the identity namespace and, with the switch on, to `gitops_cloud_console_namespace`. `no_log: true` on each, comments saying why it is generated once and why it is published twice. Verify `ansible-lint` is clean, and with `ansible localhost -m debug` evaluate the two `when` conditions and the loop list for: nothing stored; stored; stored with the switch on. Expected: generate / reuse / reuse, and one / one / two namespaces (two / two with the switch on from the start).
- [x] 2.3 `README.md`, "GitOps and the AI factory": add the client secret to the list of credentials generated on the first run and reused (line 752), naming the Secret, its key and its two namespaces. Verify the names match `vars/main.yml`.

## 3. First administrator of the cloud realm

- [x] 3.1 Add `gitops_cloud_realm_admin_secret: "cloud-realm-admin"` to `ansible/roles/gitops/vars/main.yml` and `gitops_cloud_realm_admin_user: "cloud-admin"` to `defaults/main.yml` after `gitops_keycloak_admin_user` (line 143). Verify `ansible-lint` is clean.
- [x] 3.2 In `ansible/roles/gitops/tasks/main.yml`, after the tasks of 2.2, add the three tasks of the bootstrap-administrator pattern (lines 208-240): look up, note whether `password` is stored, create `username` and a 32-character `password` only when it is not. `no_log: true`, and a comment that the identity provider takes the password when it creates the account. Verify `ansible-lint` is clean and, by evaluating the `when` with `ansible localhost -m debug` for an empty and a populated lookup result, that a replay skips the write.
- [x] 3.3 `README.md`, same section: the realm administrator's Secret, that its password is an initial one the first sign-in replaces, and what a rebuilt cluster with a restored identity database means for both credentials (design, Risks). Verify against `design.md`.
- [x] 3.4 `CHANGELOG/CHANGELOG-1.5.md`, under *Improvement*, one entry in the file's style: the console namespace at `restricted` as a destination with the switch on, and the two generated-once credentials. Verify it names the namespace and both Secrets and no installation value.

## 4. Integration, and the live cluster

- [x] 4.1 Run `cd ansible && ansible-lint`, and the `lint` job's shellcheck commands from `CLAUDE.md`; both clean (no script changes, so shellcheck is unchanged from `main`). Run `openspec validate cloud-console-prerequisites --strict`; valid. Scan the diff and this change folder for site data (domains, host names, private prefixes, home paths, key prefixes); no hit.
- [ ] 4.2 After merge, on the live cluster (owner): replay with the switch on and `--ansible-tags gitops`. Verify: `kubectl get ns gcloud-console -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}'` prints `restricted`; the AppProject's destinations (`kubectl -n <gitops namespace> get appproject ai-factory -o jsonpath='{.spec.destinations[*].namespace}'`) include `gcloud-console`; `cloud-portal-oidc` exists in the identity namespace and in `gcloud-console`, `cloud-realm-admin` in the identity namespace.
- [ ] 4.3 After merge (owner): the two copies of the client secret are equal, compared without printing them (`kubectl get secret cloud-portal-oidc -n <ns> -o jsonpath='{.data.client-secret}' | sha256sum` in each namespace gives the same digest), and a second replay of the `gitops` tag reports `ok`, not `changed`, on every task added by this change.
- [ ] 4.4 After merge (owner): the existing `cloud-in-k8s` Application is still `Synced` and `Healthy` after the replay, proving the project still admits its source. Only then is the GitOps repository's `cloud-console-rollout` change merged.

## Workflow follow-up

- The GitOps repository's `cloud-console-rollout` change is merged by the owner after 4.2 to 4.4, never by an agent.
- Once the platform runs from the GitOps repository's own chart: a follow-up change here drops the cloud-in-k8s git repository from the project's sources (`gitops_cloud_in_k8s_repo_url`, the conditional in `gitops_project_source_repos`, the requirement "The root project admits the cloud-in-k8s repository as a source on request", its README paragraph).
- The archive workflow archives this change once every box above is ticked.

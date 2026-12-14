# Tasks

## 1. Roles

- [x] 1.1 `gitops`: drop the GitLab namespaces, bootstrap, S3 tasks and templates, MinIO client, factory-apps project and policies, the build namespace; Localhost AppArmor policy without exception
- [x] 1.2 `crio`: drop the `buildkitd` profile and its tasks
- [x] 1.3 `csi`: no object store user namespace, no `bucketOwner`
- [x] 1.4 Git over SSH: HAProxy frontend/backend, Traefik entrypoint, NodePort variable, bare-metal ufw rule and port check

## 2. Scripts and docs

- [x] 2.1 `up`, `deploy-to-libvirt`, `deploy-to-baremetal`: drop the two flags and their checks
- [x] 2.2 README (GitLab sections out, leftovers section in), CHANGELOG

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint`, the CI shellcheck lines, `openspec validate remove-gitlab-prereqs --strict`; `git grep -i gitlab` outside CHANGELOG and archived changes lists only history
- [x] 3.2 After merge, on the bare-metal cluster: the wrapper loses the two flags; `--ansible-tags haproxy,ingress,gitops` replay, then the README leftovers deleted: nothing listens on 2222, `localhost-apparmor-profiles` has the single match condition `outside-kube-system`, every Argo CD app Synced/Healthy, a pod with a Localhost AppArmor profile refused outside `kube-system` (server-side dry run)
- [x] 3.3 On the S3 server: GitLab's buckets, users and policies deleted, `gitlab-backups` included

## Live notes

- 3.2 (bare-metal cluster): the wrapper lost the two flags; the first `haproxy,ingress,gitops` replay stopped at the AppArmor policy (a forced replace needs the object's resourceVersion), fixed by #77 (its match conditions are set with a JSON patch). After the second replay: nothing listens on 2222, Traefik serves only `web` and `websecure`, the root project lists none of the three namespaces, and `localhost-apparmor-profiles` has the single condition `outside-kube-system` (a server-side dry run refuses a Localhost profile in `ai-llm` and admits it in `kube-system`). Then deleted by hand: the three namespaces, `factory-apps` and its eight policies with their bindings, the `buildkitd` profile, and the four 2222 ufw rules. Every Argo CD application Synced/Healthy.
- 3.3: the twelve `factory-gitlab-*` buckets, the users `gitlab-objects` and `gitlab-backup` with their policies, and the object-locked `gitlab-backups` bucket (by the owner's decision, with the lock bypassed) deleted. Only the Velero bucket is left.

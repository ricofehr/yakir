# Proposal

## Why

GitHub stays the git source of every project. ai-factory removed the in-cluster GitLab, its
runners, the delivery chain (the `factory-prod`/`factory-review` ApplicationSets) and BuildKit
(its change `remove-gitlab`). What yakir set up for them is now unused: namespaces, Secrets,
an AppProject and its admission policies, an AppArmor profile, S3 buckets and users, an
off-site backup store, Git over SSH on 2222, and two deploy flags the bare-metal path required.

## What Changes

- **`gitops` role**:
  - stops creating `ai-gitlab`, `ai-runners` and `ai-build` (and drops them from the root
    project's destinations);
  - drops GitLab's bootstrap (`gitlab.yml`, `offsite.yml`, `object_store.yml`,
    `minio_client.yml`, their policy templates and the MinIO client pin), the Valkey password,
    the off-site and object store Secrets;
  - drops the `factory-apps` project and its `factory-apps-*` admission policies, and the
    task removing their old multi-kind predecessors;
  - the `localhost-apparmor-profiles` policy now refuses a Localhost profile to every pod
    outside `kube-system` (no build namespace exception); its match conditions are then set
    whole with a JSON patch, so a live cluster loses the old exemption (an apply merges
    them by name, and a replace is refused without the object's resourceVersion).
- **`crio` role**: no `buildkitd` AppArmor profile.
- **`csi` role (Rook)**: no object store users in `ai-gitlab`, no `bucketOwner` claim field.
- **Git over SSH**: HAProxy's `:2222` frontend, Traefik's `gitlab-shell` entrypoint and its
  NodePort variable, and the bare-metal ufw rule and port check for 2222 go.
- **Deploy scripts** (`up`, `deploy-to-libvirt`, `deploy-to-baremetal`): **BREAKING**,
  `--gitlab-backup-passphrase-file` and `--minio-admin-credentials-file` are removed, and
  bare-metal `--gitops-repo` no longer requires `--backup-server` and the MinIO admin file.
- **README**: the GitLab sections go; a section lists the leftovers of a running cluster to
  delete by hand once. **CHANGELOG**.

## Capabilities

### New Capabilities

### Modified Capabilities

- `git-ssh-ingress`, `offsite-backup-store`: every requirement removed.
- `object-storage`: the bucket-owner requirement removed.
- `factory-bootstrap`: GitLab, build namespace, BuildKit and factory-apps requirements removed;
  the Localhost AppArmor requirement replaced (no exception); the AppProject requirement no
  longer lists `ai-gitlab`.
- `baremetal-deployment`: GitLab's S3 requirements removed; HAProxy listens on 80 and 443.

## Impact

- Branch: `chore/remove-gitlab-prereqs`.
- Files: `ansible/roles/{gitops,crio,csi,haproxy,ingress,baremetal_host,cert_manager}/`,
  `ansible/group_vars/{all/global,leader/gitops,leader/ingress,managers/haproxy}`, `up`,
  `deploy-to-libvirt`, `deploy-to-baremetal`, `README.md`, `CHANGELOG/CHANGELOG-1.5.md`.
- Live, once, by hand (README): replay `haproxy,ingress,gitops` first, then delete the three namespaces, the AppProject and policies, the
  AppArmor profile and the 2222 ufw rules; drop the two flags
  from any wrapper; delete GitLab's buckets, users and policies on the S3 server, including the
  locked off-site bucket (owner's decision: no GitLab data is kept).

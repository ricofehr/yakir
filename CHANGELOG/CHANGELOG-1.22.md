# v1.22.1

## Changes by Kind

### Bug Fix

- Replace the match conditions of the Localhost AppArmor policy with a JSON patch, since an apply kept the stale outside-the-build-namespace condition and the forced replace was refused

# v1.22.0

## Changes by Kind

### Improvement

- Remove the GitLab-era prerequisites now that GitHub stays the git source: the ai-gitlab, ai-runners and ai-build namespaces, GitLab's credentials, S3 buckets and off-site store, the factory-apps project and its policies, the buildkitd AppArmor profile, Git over SSH on 2222, and the --gitlab-backup-passphrase-file and --minio-admin-credentials-file flags (BREAKING for wrappers passing them). The Localhost AppArmor policy now has no namespace exception but kube-system. On Rook clusters, the object store no longer admits users in ai-gitlab and claims no longer accept bucketOwner

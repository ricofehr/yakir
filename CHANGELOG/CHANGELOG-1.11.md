# v1.11.0

## Changes by Kind

### Improvement

- Bootstrap the factory's GitLab: the ai-gitlab namespace, a generated valkey-auth and an off-site backup secret (--gitlab-backup-passphrase-file)
- Create an object-locked gitlab-backups bucket on the backup MinIO with a write-only user that cannot delete, from admin credentials kept on the controller (--minio-admin-credentials-file)
- Point the rook-ceph-bucket StorageClass at the existing object store and let ai-gitlab own its bucket claims
- Serve git over SSH: a gitlab-shell Traefik entrypoint on NodePort 30022 behind HAProxy on port 2222

## REMOVED Requirements

### Requirement: Port 2222 on the VIP reaches Traefik's gitlab-shell entrypoint
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). No git server runs in the cluster.
**Migration**: None: repositories are cloned from GitHub.


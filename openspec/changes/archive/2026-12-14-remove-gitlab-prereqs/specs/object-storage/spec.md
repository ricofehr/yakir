## REMOVED Requirements

### Requirement: The factory can own its buckets
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). GitLab was the only workload creating object store users and owner-bound claims.
**Migration**: None. A workload that needs its own object store user adds its namespace to csi_rook_object_user_namespaces.


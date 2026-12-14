## REMOVED Requirements

### Requirement: The off-site bucket is versioned and expires on a schedule
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The off-site store held GitLab's backups only.
**Migration**: None. The bucket, its user and policy are deleted on the S3 server by hand (README).

### Requirement: Archives cannot be purged by overwriting them
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The off-site store held GitLab's backups only.
**Migration**: None. The bucket, its user and policy are deleted on the S3 server by hand (README).

### Requirement: The admin credential never enters the cluster
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The off-site store held GitLab's backups only.
**Migration**: None. The bucket, its user and policy are deleted on the S3 server by hand (README).

### Requirement: The GitLab backup user cannot delete
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The off-site store held GitLab's backups only.
**Migration**: None. The bucket, its user and policy are deleted on the S3 server by hand (README).

### Requirement: A rebuilt cluster regains access without manual steps
**Reason**: GitHub stays the git source; ai-factory removed GitLab, its runners, the delivery chain and BuildKit (its change remove-gitlab). The off-site store held GitLab's backups only.
**Migration**: None. The bucket, its user and policy are deleted on the S3 server by hand (README).


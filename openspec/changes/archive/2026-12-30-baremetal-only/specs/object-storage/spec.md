## REMOVED Requirements

### Requirement: The bucket StorageClass provisions on the real store
**Reason**: Rook-Ceph is removed with the VM paths; bare metal has no in-cluster object store.
**Migration**: Velero keeps its external S3 (`backup_s3_*`). An in-cluster S3 store (Garage)
comes in a later change.

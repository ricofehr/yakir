# object-storage Specification

## Purpose
Lets cluster workloads get Ceph RGW buckets and S3 users declaratively, through the
cluster's bucket StorageClass and object-store users.

## Requirements

### Requirement: The bucket StorageClass provisions on the real store
The `rook-ceph-bucket` StorageClass SHALL name the object store yakir creates (`my-store`).

#### Scenario: A bucket claim
- **WHEN** an ObjectBucketClaim names `rook-ceph-bucket`
- **THEN** a bucket is created on `my-store` and the claim binds

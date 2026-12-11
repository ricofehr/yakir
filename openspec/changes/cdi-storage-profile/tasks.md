# Tasks

## 1. Role

- [x] 1.1 Add `virtualization_storage_class: "rook-ceph-block"` and `virtualization_storage_profile` (`claimPropertySets` RWX Block, RWO Block, RWO Filesystem; `cloneStrategy: csi-clone`; `dataImportCronSourceFormat: pvc`) to `ansible/roles/virtualization/defaults/main.yml`
- [x] 1.2 Map `virtualization_storage_class` to `global_storage_class` in `ansible/group_vars/leader/virtualization`
- [x] 1.3 In `ansible/roles/virtualization/tasks/main.yml`, after "Wait for CDI to be available": wait for the StorageProfile (retrying API errors, then failing with a message naming the StorageClass), merge-patch its spec with the variable, then wait for and assert its status lists the claim property sets

## 2. Docs

- [x] 2.1 README, cloud-in-k8s section: the StorageProfile, why it is needed, that the role owns the keys it sets, the shared-volume caveat, and the corrected snapshot bullet
- [x] 2.2 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 Check the patch body renders to the expected JSON off-cluster, and that the StorageProfile CRD accepts it (server-side dry run, nothing persisted)
- [x] 3.3 Grep the diff and the change folder for personal or lab data

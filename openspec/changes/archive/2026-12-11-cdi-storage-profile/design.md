# Design

## Context

CDI's controller creates one StorageProfile per StorageClass, named after it. It fills the
profile's status from `spec`, falling back to its built-in table keyed by provisioner. The
`csi` role names its Rook provisioners after the Rook namespace (`kube-rook.rbd.csi.ceph.com`),
which is not in the table, so `status.claimPropertySets` stays empty and every DataVolume
without explicit access modes is refused. CDI v1.67.0's entry for `rook-ceph.rbd.csi.ceph.com`
is `[RWX Block, RWO Block, RWO Filesystem]`, clone strategy `csi-clone`, import-cron format
`snapshot` (`pkg/storagecapabilities/storagecapabilities.go`).

## Decisions

- **Set the spec rather than rename the provisioner.** Renaming the StorageClass provisioner
  would mean recreating the StorageClass and moving Rook's namespace, and would break every
  existing PV. CDI's documented way out is the profile's spec.
- **Copy CDI's entry, with one exception.** `ReadWriteMany` Block first, because RBD supports
  it in block mode and KubeVirt needs it to live-migrate a machine. The import-cron source
  format is `pvc`, not `snapshot`, because the cluster has no VolumeSnapshot CRDs, and a
  snapshot-format cron would never become ready.
- **Variables.** `virtualization_storage_class` maps from `global_storage_class`, the class
  disks are imported into by default. `virtualization_storage_profile` is a role default holding
  the spec, so another backend can override it from `group_vars`.
- **Tasks**, after "Wait for CDI to be available":
  1. Wait for the StorageProfile to exist: `kubernetes.core.k8s_info` with `until` on
     `resources | length > 0`. CDI creates it shortly after it becomes available.
     API errors are retried; if the profile never appears, an assert fails with a message
     pointing at the StorageClass name.
  2. Set its spec with `kubernetes.core.k8s`, `state: patched`, merge patch, and
     `definition.spec` the variable. A merge patch replaces each list as a whole, so a
     hand-made `claimPropertySets` is overwritten and an unchanged one reports no change.
  3. Wait for `status.claimPropertySets` to equal the variable's, then assert it. CDI ignores
     a set it rejects (one without a volume mode) although the API accepts it, so only the
     status says whether imports will work.
- **No StorageProfile for CephFS.** Nothing imports into it today. Adding a profile is a
  one-entry override if that changes.

## Risks / Trade-offs

- **New volumes become `ReadWriteMany` Block where a profile was edited to `ReadWriteOnce`.**
  Intended: live migration. Existing volumes are untouched.
- **Two writers.** RBD images here have no exclusive lock and Ceph CSI attaches `ReadWriteMany`
  Block on several nodes, so only KubeVirt's migration handover serialises writers. Whoever can
  create pods or machines in a disk's namespace can attach it twice; the platform's controller
  must refuse a second read-write attachment. The README says so.
- **The profile's listed keys now belong to the role.** A hand edit of one lasts until the next
  `virtualization` run; a merge patch leaves keys out of the variable alone. The README says so.

## Rollout

After the merge: check that `terraform plan` shows no changes, then run the `virtualization`
tag alone. Expected: the StorageProfile task reports changed once, `status.claimPropertySets`
lists the three sets, and a second run reports no change on that task.

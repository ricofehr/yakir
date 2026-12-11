# Proposal

## Why

CDI picks the access mode, volume mode and clone strategy of the volumes it creates from a
table keyed by provisioner name. That table knows upstream Rook's `rook-ceph.rbd.csi.ceph.com`,
but this repository runs Rook in its own namespace, so the block StorageClass's provisioner is
named after it (`kube-rook.rbd.csi.ceph.com`). CDI does not recognise it: the StorageProfile
of the default StorageClass stays empty (`Recognized=False`, `UnrecognizedProvisioner`), and
every disk image import fails with "no accessMode specified in StorageProfile". Without a
manual patch, no virtual machine disk can be created.

## What Changes

- **`virtualization` role.** Once CDI is available, it waits for CDI to create the
  StorageProfile of the block StorageClass, then sets that profile's spec. The values are
  CDI v1.67.0's own entry for Rook RBD:
  - `claimPropertySets`: `ReadWriteMany`/`Block` first, so virtual machines can
    live-migrate, then `ReadWriteOnce`/`Block` and `ReadWriteOnce`/`Filesystem`;
  - `cloneStrategy: csi-clone`;
  - `dataImportCronSourceFormat: pvc`. CDI's entry says `snapshot`, but this cluster has no
    VolumeSnapshot CRDs.
- **The values are role variables**, `virtualization_storage_class` (from
  `global_storage_class`) and `virtualization_storage_profile`. A replay with unchanged values
  changes nothing.
- **The role checks CDI adopted them.** It fails, with a message for the operator, when the
  StorageProfile never appears or its status does not list the claim property sets.
- **README and CHANGELOG**, including a note that `ReadWriteMany` Block disks are not
  protected against two writers.

## Capabilities

### New Capabilities

### Modified Capabilities

- `virtual-machine-runtime`: adds a requirement saying that CDI knows how to provision volumes
  on the block StorageClass.

## Impact

- Branch: `feat/cdi-storage-profile`
- Files:
  - `ansible/roles/virtualization/{defaults,tasks}/main.yml`
  - `ansible/group_vars/leader/virtualization`
  - `README.md`, `CHANGELOG/CHANGELOG-1.5.md`
- **A cluster whose profile was edited by hand.** The next `virtualization` run replaces the
  edited keys with the role's values. Volumes created after it are `ReadWriteMany`
  Block. Existing volumes keep their mode.
- **Not changed.** The CephFS StorageClass gets no profile, since nothing imports into it, and
  no VolumeSnapshot CRDs are added.

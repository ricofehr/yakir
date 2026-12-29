# v1.18.1

## Changes by Kind

### Improvement

- Leave out of the CDI operator manifest the CRD version its operator retires (v1alpha1 of cdis.cdi.kubevirt.io), so a replay of the virtualization step no longer changes the CRD; refuse a release whose CRD would be left without a stored version, with an off-cluster test (roles/virtualization/tests/cdi-crd/run.sh)

# v1.18.0

## Changes by Kind

### Improvement

- Set the CDI StorageProfile of the default StorageClass (ReadWriteMany then ReadWriteOnce Block, ReadWriteOnce Filesystem, csi-clone, pvc import-cron format), which CDI leaves empty for a Rook provisioner named after a non-default namespace, so disk image imports no longer fail; fail the step when CDI does not adopt it

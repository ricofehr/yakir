# Proposal

## Why

Every run of the `virtualization` step reports the CDI operator as changed, even when nothing
needs changing. The pinned `cdi-operator.yaml` (v1.67.0) declares the `cdis.cdi.kubevirt.io`
CRD with two versions, `v1alpha1` (served, not stored) and `v1beta1` (stored). Once installed,
the CDI operator retires `v1alpha1` and removes it from the CRD. Each replay applies the manifest
and adds it back, so the CRD's generation goes up and the run reports `changed`. The operator
then removes it again. `kubectl diff` of the manifest against a running cluster shows that CRD
version as the only difference. The repository's rule is that every task is safe to run twice
without change, and the existing spec scenario "Replay: the run reports no change to CDI"
already says so. This change makes that true.

## What Changes

- **`virtualization` role.** Before applying the CDI operator manifest, it removes from the
  `cdis.cdi.kubevirt.io` CRD the versions listed in a new role constant,
  `virtualization_cdi_retired_crd_versions: ["v1alpha1"]`, the versions the operator removes
  itself. The checksum is still verified on the manifest as published, before the change.
- **An assert** refuses a manifest whose `cdis` CRD is missing, appears more than once, or no
  longer has a stored version after the filter. A new CDI release that restructures its CRD
  then fails loudly instead of applying something unexpected.
- **An off-cluster test**, `roles/virtualization/tests/cdi-crd/run.sh`, of the filter and the
  assert.
- **CHANGELOG.**

## Capabilities

### New Capabilities

### Modified Capabilities

- `virtual-machine-runtime`: the "CDI is available" requirement says the retired CRD version is
  not applied back. A scenario covers the run after the operator has retired it.

## Impact

- Branch: `fix/cdi-replay-idempotence`
- Files:
  - `ansible/roles/virtualization/{vars,tasks}/main.yml`
  - `ansible/roles/virtualization/tests/cdi-crd/` (new)
  - `CHANGELOG/CHANGELOG-1.5.md`
- **Running clusters.** After the operator's own cleanup, the CRD there serves and stores
  `v1beta1` only, so the filtered manifest matches it. The next run reports no change on the
  CDI operator, and the CRD's generation stops rising.
- **Fresh installs.** `v1alpha1` is never served. Nothing stores objects in it (the stored
  version is `v1beta1`, and the CDI CR manifest uses `v1beta1`), so the operator would have
  removed it anyway.
- **Bumping CDI.** Check whether the new release still ships, and the operator still retires,
  the listed versions; the assert catches a CRD that lost its stored version.

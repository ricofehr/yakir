# Design

## Context

`kubectl diff -f cdi-operator.yaml` against a cluster running CDI v1.67.0 differs in one
object only, the `cdis.cdi.kubevirt.io` CRD: the manifest has `v1alpha1` (served, not stored)
and `v1beta1` (stored); the cluster has `v1beta1`, with `status.storedVersions: [v1beta1]`. The
operator drops `v1alpha1` from the CRD after installing. The `kubernetes.core.k8s` task
applying the manifest puts it back, so the CRD's generation rises on every run and the task
reports `changed`.

## Decisions

- **Filter the manifest, not the comparison.** The documents are parsed after the checksum
  check, as now. The `cdis` CRD gets
  `spec.versions | rejectattr('name', 'in', ...)`, the constant flattened into a list so a bare
  string still matches whole names. It is moved to the front of the list, ahead of the
  `cdi` Namespace, which is harmless as the CRD is cluster-scoped. The other seven documents
  are applied unchanged. A `changed_when` override was rejected: it would hide real changes in
  the other documents too.
- **A constant in role `vars/`.** `virtualization_cdi_retired_crd_versions: ["v1alpha1"]` sits
  next to the pinned URLs and checksums, because it describes the pinned release, not the
  environment.
- **Assert before applying.** Exactly one `cdis` CRD in the manifest, and, after the filter,
  exactly one version with `storage: true`, as the API server requires. A version still listed in a cluster's
  `status.storedVersions` cannot be removed: the API server would refuse the apply, which fails
  the run loudly, so the role does not check that itself.
- **The CRD name is a constant too**, `virtualization_cdi_crd`, also used by the task waiting
  for the CRD to be established.
- **Off-cluster test.** `roles/virtualization/tests/cdi-crd/run.sh` runs the filter and assert,
  taken from the role, against synthetic manifests shaped like CDI's: as pinned, the constant as
  a string, a release without the retired version, the stored version retired, the CRD missing,
  the CRD twice. Same pattern as `roles/cni/tests/pod-pool/`.
- **No other change.** The checksum is computed on the manifest as published; the CR and
  KubeVirt manifests are untouched.

## Risks / Trade-offs

- **A future CDI release might rely on `v1alpha1` being served during its upgrade.** v1.67.0
  stores `v1beta1` and its own operator removes `v1alpha1`; a version bump should recheck the
  list, as the proposal says.

## Rollout

After the merge: check that `terraform plan` shows no changes, then run the `virtualization`
tag twice. Expected on both runs: "Deploy the CDI operator" reports no change, the
`cdis.cdi.kubevirt.io` CRD keeps its generation, and the run recap shows `changed=0`.

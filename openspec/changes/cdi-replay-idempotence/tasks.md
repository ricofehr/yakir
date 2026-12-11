# Tasks

## 1. Role

- [x] 1.1 Add `virtualization_cdi_retired_crd_versions: ["v1alpha1"]` to `ansible/roles/virtualization/vars/main.yml`, with a comment on why
- [x] 1.2 In `ansible/roles/virtualization/tasks/main.yml`, before "Deploy the CDI operator": build the operator documents with the retired versions removed from the `cdis.cdi.kubevirt.io` CRD (CRD first), and assert exactly one such CRD with a stored version left
- [x] 1.3 Apply the filtered documents in "Deploy the CDI operator"

- [x] 1.4 Reuse `virtualization_cdi_crd` in the task waiting for the CRD; flatten the retired-versions constant so a bare string matches whole names
- [x] 1.5 Commit `ansible/roles/virtualization/tests/cdi-crd/` (`run.sh`, `build.py`, `cases.yml`), 6 cases; a flipped filter makes it fail

## 2. Docs

- [x] 2.1 CHANGELOG-1.5 entry

## 3. Verify

- [x] 3.1 `cd ansible && ansible-lint` clean
- [x] 3.2 Off-cluster: render the filtered documents from the pinned manifest and check the `cdis` CRD has only `v1beta1`, 8 documents remain, and the CRD comes first; check the assert fails on a manifest without a stored version
- [x] 3.3 Server-side `kubectl diff` of the filtered documents against the cluster shows no difference (nothing persisted)
- [x] 3.4 Grep the diff and the change folder for personal or lab data

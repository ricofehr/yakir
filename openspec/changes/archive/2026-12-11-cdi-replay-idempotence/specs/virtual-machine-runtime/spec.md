## MODIFIED Requirements

### Requirement: CDI is available
With the switch on, the cluster SHALL run CDI v1.67.0, and the run SHALL wait until its `CDI`
resource reports Available. The run SHALL NOT apply back the versions of the
`cdis.cdi.kubevirt.io` CRD that the CDI operator retires (`v1alpha1`), and SHALL refuse a
manifest whose `cdis` CRD is missing, duplicated, or left without a stored version.

#### Scenario: After the virtualization step
- **WHEN** the step completes
- **THEN** `cdi` reports the condition Available

#### Scenario: Replay
- **WHEN** the step runs again on a cluster where CDI is available
- **THEN** the run reports no change to CDI

#### Scenario: Version retired by the operator
- **GIVEN** a cluster whose `cdis.cdi.kubevirt.io` CRD lists only `v1beta1`, after the operator
  retired `v1alpha1`
- **WHEN** the step runs
- **THEN** the task deploying the CDI operator reports no change, and the CRD's generation does
  not change

#### Scenario: Unexpected CRD in a new release
- **GIVEN** an operator manifest whose `cdis` CRD would have no stored version once the retired
  versions are removed
- **WHEN** the step runs
- **THEN** the run fails before applying the CDI operator

## MODIFIED Requirements

### Requirement: CDI can provision volumes on the block StorageClass

With the switch on, once CDI is available, the `virtualization` role SHALL set the CDI
StorageProfile of `virtualization_storage_class` to `virtualization_storage_profile`. It SHALL
wait for CDI to create the profile first, and SHALL fail when the profile never appears or its
status does not list the claim property sets.

#### Scenario: Default settings

- **WHEN** `virtualization_storage_class` and `virtualization_storage_profile` are not
  overridden
- **THEN** the profile of `local-path` has the claim property set `ReadWriteOnce`/`Filesystem`
  only, clone strategy `copy`, import-cron source format `pvc`

#### Scenario: Provisioner unknown to CDI

- **GIVEN** a StorageClass whose provisioner CDI does not recognise, and a
  `virtualization_storage_profile` naming its claim property sets
- **WHEN** the virtualization step completes
- **THEN** the StorageProfile's spec holds those claim property sets and strategies, and its
  status lists them

#### Scenario: Replay

- **WHEN** the step runs again with the same values
- **THEN** the task setting the StorageProfile reports no change

#### Scenario: Profile changed by hand

- **GIVEN** a StorageProfile patched by hand to other claim property sets
- **WHEN** the step runs
- **THEN** the profile holds the role's values again

#### Scenario: CDI rejects the settings

- **GIVEN** a `virtualization_storage_profile` with a claim property set CDI rejects, such as
  one without a volume mode
- **WHEN** the step runs
- **THEN** the run fails, saying the StorageProfile status does not list the sets

#### Scenario: StorageClass missing

- **GIVEN** a `virtualization_storage_class` that names no StorageClass
- **WHEN** the step runs
- **THEN** the run fails after waiting, naming the StorageClass to check

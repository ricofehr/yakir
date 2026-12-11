## ADDED Requirements

### Requirement: Package sources are added without apt-key

The roles SHALL add third-party package repositories by writing their signing key into a
dedicated keyring that the repository line names with `signed-by`, and SHALL NOT call
`apt-key`, so that the deployment runs on Ubuntu releases that no longer ship it.

#### Scenario: Host without apt-key

- **WHEN** the deployment runs on a host where `apt-key` is not installed
- **THEN** the cri-o and Helm repositories are added and their packages install

#### Scenario: Replay on a host that already has the keyrings

- **WHEN** the deployment runs again on a host whose cri-o and Helm keyrings exist and the
  upstream keys have not changed
- **THEN** the keyring files are not rewritten and the repository lines do not change

#### Scenario: Upstream publishes a new cri-o key

- **WHEN** the cri-o key served upstream differs from the one last downloaded (an extended
  expiry, a rotation)
- **THEN** the cri-o keyring is rebuilt from it, so apt does not keep an expired key

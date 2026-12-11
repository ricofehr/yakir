## MODIFIED Requirements

### Requirement: Package sources are added without apt-key

The roles SHALL add third-party package repositories (cri-o, Helm, Kubernetes) by writing their
signing key into a dedicated keyring that the repository line names with `signed-by`, and
SHALL NOT call `apt-key`, so that the deployment runs on Ubuntu releases that no longer ship
it. Only the primary key whose fingerprint is pinned in the role's defaults SHALL reach the
keyring, whatever else the download holds, and the keyring SHALL follow the content of that
key as upstream publishes it.

#### Scenario: Host without apt-key

- **WHEN** the deployment runs on a host where `apt-key` is not installed
- **THEN** the cri-o, Helm and Kubernetes repositories are added and their packages install

#### Scenario: Replay on a host that already has the keyrings

- **WHEN** the deployment runs again on a host whose keyrings exist and the upstream keys have
  not changed
- **THEN** the keyring files are not rewritten and the repository lines do not change

#### Scenario: Upstream publishes a new cri-o key

- **WHEN** the cri-o key served upstream differs from the one last downloaded but keeps its
  fingerprint (an extended expiry)
- **THEN** the cri-o keyring is rebuilt from it, so apt does not keep an expired key

#### Scenario: Upstream publishes a new Kubernetes or Helm key

- **WHEN** the Kubernetes or Helm key served upstream differs from the one last downloaded
  but keeps its fingerprint (an extended expiry)
- **THEN** that keyring is rebuilt from it, so apt does not keep an expired key

#### Scenario: Unexpected key

- **WHEN** a key URL serves a key without the pinned fingerprint
- **THEN** the run fails with a message naming the URL and the expected fingerprint, and the
  keyring apt reads is not changed

#### Scenario: Download holding another key besides the pinned one

- **WHEN** a key URL serves the pinned key together with another key, or a key that carries
  the pinned key only as a subkey
- **THEN** only the pinned primary key is written into the keyring, or the run fails without
  changing it

#### Scenario: An interrupted run downloaded a new copy of a key

- **WHEN** a run stopped after downloading a new copy of a key and the next run downloads the
  same copy
- **THEN** the next run still rebuilds the keyring from it

#### Scenario: Legacy global Helm key

- **WHEN** an earlier run imported the Helm key into `/etc/apt/trusted.gpg`
- **THEN** the run deletes it from there, leaving it trusted only for the Helm repository,
  and the other keys of that file stay readable by apt

## MODIFIED Requirements

### Requirement: Shell scripts and Ansible are linted in CI
Each language whose linter passes on the current tree SHALL be linted by a CI job on every pull
request, and the agent rules SHALL name the job that does it. The jobs SHALL run on the cluster's
self-hosted runners (`runs-on: yakir`).

#### Scenario: Shell scripts are linted on pull requests
- **WHEN** a pull request is opened
- **THEN** the `lint` job runs shellcheck on every tracked shell script and on
  `deploy-to-baremetal` and `deploy-lib.sh`, and the existing `build` job runs ansible-lint

#### Scenario: Jobs run on the cluster runners
- **WHEN** either lint job starts
- **THEN** it runs on a runner of the `yakir` scale set, not on a GitHub-hosted runner

## ADDED Requirements

### Requirement: The Ansible lint does not depend on Galaxy
The `build` job SHALL run the same command as a local run (`ansible-lint --offline` from
`ansible/`). When Ansible Galaxy fails, it SHALL install the collections pinned in
`ansible/requirements.yml` from their source repositories at pinned commits, and it SHALL fail when
an installed version differs from the pinned one.

#### Scenario: Galaxy is unavailable
- **WHEN** Ansible Galaxy answers with an error while the `build` job installs the collections
- **THEN** the job installs each collection from its GitHub repository at the pinned commit and
  ansible-lint runs and decides the result

#### Scenario: Fallback pin out of date
- **WHEN** `ansible/requirements.yml` pins a version the fallback commit does not provide
- **THEN** the `build` job fails and names the collection and both versions, whether Galaxy is up
  or not

## MODIFIED Requirements

### Requirement: Specialist agents per language in three harness formats
The repository SHALL provide a quality reviewer, a security reviewer and one implementation
agent per language it is written in (Ansible, Shell), each in the Claude Code
(`.claude/agents/`), opencode (`.opencode/agents/`) and Antigravity (`.agents/agents/`) formats.

#### Scenario: Every agent exists in every format
- **WHEN** the agent directories of the three harnesses are listed
- **THEN** each contains `quality-reviewer`, `security-reviewer`, `ansible-ic` and `shell-ic`,
  and none contains `terraform-ic`

### Requirement: Dependabot covers every dependency manifest
Dependabot SHALL check weekly the GitHub Actions workflows and every package ecosystem that has a
manifest in the repository, grouping minor and patch updates per ecosystem.

#### Scenario: Ecosystems with a manifest are covered
- **WHEN** `.github/dependabot.yml` is read
- **THEN** it has weekly entries for `github-actions`, `pip` (root `requirements.txt`) and
  `gomod` (the networks-policy test module), each with a minor-and-patch group, and no
  `terraform` entry

## ADDED Requirements

### Requirement: Shell scripts and Ansible are linted in CI
Each language whose linter passes on the current tree SHALL be linted by a CI job on every pull
request, and the agent rules SHALL name the job that does it.

#### Scenario: Shell scripts are linted on pull requests
- **WHEN** a pull request is opened
- **THEN** the `lint` job runs shellcheck on every tracked shell script and on
  `deploy-to-baremetal` and `deploy-lib.sh`, and the existing `build` job runs ansible-lint

## REMOVED Requirements

### Requirement: Every language with a CI-ready linter is linted in CI
**Reason**: Terraform is removed. Its VM scenarios go with the VM paths; replaced by "Shell scripts and Ansible are linted in CI".
**Migration**: None.

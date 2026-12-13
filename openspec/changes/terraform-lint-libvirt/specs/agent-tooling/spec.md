## MODIFIED Requirements

### Requirement: Every language with a CI-ready linter is linted in CI
Each language whose linter passes on the current tree SHALL be linted by a CI job on every pull
request, and the agent rules SHALL name the job that does it.

#### Scenario: Shell scripts are linted on pull requests
- **WHEN** a pull request is opened
- **THEN** the `lint` job runs shellcheck on every tracked shell script, and the existing `build`
  job runs ansible-lint

#### Scenario: Terraform is linted on pull requests
- **WHEN** a pull request is opened on a tree that holds `.tf` files
- **THEN** the `lint` job runs `terraform fmt -check` and `tflint --recursive` over `tf/` with the
  repository's `.tflint.hcl` (terraform ruleset, `recommended` preset), and fails on any finding

#### Scenario: The Terraform code passes its own gate
- **WHEN** `terraform fmt -check -recursive tf`, tflint over `tf/` and, in `tf/libvirt`,
  `terraform init -backend=false && terraform validate` are run on the tree
- **THEN** each one exits successfully with no finding

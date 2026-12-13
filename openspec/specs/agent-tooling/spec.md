# agent-tooling Specification

## Purpose
Defines how the repository equips coding agents and contributors on its own: committed rules,
skills and agents for every supported harness, dependency update coverage and CI lint coverage.

## Requirements

### Requirement: Agent rules are self-contained
The repository SHALL hold every rule an agent needs to follow its workflow in committed files
(`CLAUDE.md`, with `AGENTS.md` and the harness notes pointing at it), and those files SHALL NOT
reference anything in a user's home directory.

#### Scenario: Fresh clone without home configuration
- **WHEN** an agent works in a clone on a machine with no user-level agent configuration
- **THEN** `CLAUDE.md` describes the workflow phases, development rules, coding style, specialist
  agents, PR discipline and the no-personal-data rule, and names only files inside the repository

#### Scenario: No home paths in the rules
- **WHEN** the committed rules, skills and agents are searched for home-directory paths
- **THEN** none is found

### Requirement: Workflow skills are committed for every harness
The chain skills (`new-task`, `post-impl-check`, `push-pr`) and the OpenSpec skills SHALL be
committed once in `.agents/skills/`, and Claude Code SHALL reach each of them through a relative
link in `.claude/skills/`.

#### Scenario: Claude Code resolves a shared skill
- **WHEN** `.claude/skills/<name>` is listed for any skill in `.agents/skills/`
- **THEN** it is a relative symbolic link to `../../.agents/skills/<name>` that resolves

### Requirement: Specialist agents per language in three harness formats
The repository SHALL provide a quality reviewer, a security reviewer and one implementation
agent per language it is written in (Ansible, Shell, Terraform), each in the Claude Code
(`.claude/agents/`), opencode (`.opencode/agents/`) and Antigravity (`.agents/agents/`) formats.

#### Scenario: Every agent exists in every format
- **WHEN** the agent directories of the three harnesses are listed
- **THEN** each contains `quality-reviewer`, `security-reviewer`, `ansible-ic`, `shell-ic` and
  `terraform-ic`

### Requirement: Dependabot covers every dependency manifest
Dependabot SHALL check weekly the GitHub Actions workflows and every package ecosystem that has a
manifest in the repository, grouping minor and patch updates per ecosystem.

#### Scenario: Ecosystems with a manifest are covered
- **WHEN** `.github/dependabot.yml` is read
- **THEN** it has weekly entries for `github-actions`, `pip` (root `requirements.txt`),
  `terraform` (`tf/libvirt`) and `gomod` (the networks-policy test module), each with a
  minor-and-patch group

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

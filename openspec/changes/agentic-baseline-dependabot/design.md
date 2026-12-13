# Design

## Context

The repository is the reference for bringing an existing repository up to the baseline a new one
gets from the shared new-repository template. It already has `CLAUDE.md` with project rules,
`.claude/settings.json` with lint/verify hooks, OpenSpec 2.x skills at project scope (copies in
`.agents/skills/`, `.claude/skills/` and `.opencode/skills/`), the `build` job (ansible-lint) and
the OpenSpec archive workflow. Languages: Ansible (main), Shell (deploy scripts, test runners,
hooks), Terraform (`tf/libvirt`), plus two small Python helpers and one Go program, all inside
role test harnesses.

## Goals / Non-Goals

**Goals:**
- Render template files with the template renderer's own functions, then merge with what exists.
- Keep every existing project rule, hook, permission and workflow.

**Non-Goals:**
- Cleaning up the pre-existing Terraform debt, or linting the Python/Go test harnesses in CI.
- Branch protection rules (done separately after merge).

## Decisions

- **Languages = Ansible, Shell, Terraform.** No `python-ic` / `go-ic`: the Python and Go files
  are three test-harness scripts under `ansible/roles/*/tests/`, not code that gets delegated on
  its own; the language agents for the harness's subject (Ansible) cover them.
- **CLAUDE.md merge.** The project sections (what this is, commands, layout, playbook order,
  rules) stay verbatim; the template's generic sections are added; the coding-style table lists
  only Ansible, Shell, Terraform; the lint contract names both CI jobs (`build` in
  `ansible-lint.yml`, `lint` in `lint.yml`).
- **Skills.** `openspec update` (already initialised, `skillsScope: project`) refreshes
  `.agents/skills/` and adds the `openspec` entry skill. It also replaced the real-directory
  copies in `.claude/skills/` with relative links, removed the `.opencode/skills/` duplicates
  (`.agents/skills/.openspec-target` lists opencode as a reader of `.agents/skills/`), and removed
  the `/opsx` command files of both harnesses (OpenSpec 2.x installs skills only). The chain skills
  get the same relative links by hand.
- **Settings merge.** Template allow/ask/deny and language `allow` rules are appended without
  duplicates; the template's Stop hook is added next to the existing `verify.sh` Stop hook.
- **No pre-approved code execution.** Allow rules that can run arbitrary code (ansible-lint,
  `ansible-playbook --syntax-check`, `ansible-galaxy collection install`, tflint, `terraform
  init`/`validate`, the repo's `base-ref` script) are dropped; they prompt instead. The hooks still
  run the linters on their own. The Stop reminder prints a JSON `systemMessage` on stdout, the only
  output of a passing Stop hook Claude Code shows.
- **opencode 2.x agent format.** `steps:` from `maxTurns`, and a `permissions:` edit deny for the
  read-only reviewers.
- **Dependabot ecosystems.** `github-actions` (`/`), `pip` (`/`, `requirements.txt`),
  `terraform` (`/tf/libvirt`), `gomod` (`/ansible/roles/multus/tests/networks-policy`). Not
  covered because Dependabot has no ecosystem for them: Ansible Galaxy collections
  (`ansible/requirements.yml`, pinned by hand) and Helm chart / image versions held in role
  variables. Nothing excluded: the repository has no vendored code or generated directory. The `dmacvicar/libvirt` provider is 0.x, so a 0.7 → 0.8 bump is grouped as
  "minor" — reviewers should treat it as breaking.
- **Lint gap = Shell only.** New `lint.yml` job `lint`: shellcheck on every tracked `*.sh`, plus
  `shellcheck -x` on `deploy-to-libvirt` / `deploy-to-baremetal` and `shellcheck -e SC1091 up`
  (extensionless scripts; SC1091 is the environmental venv source). All clean today. Checkout
  SHA reused from the archive workflow, no `paths:` filter.
- **Terraform not gated in CI (deviation from the shared brief).** `tf/libvirt` fails
  `terraform fmt -check` and carries 29 tflint warnings that `.claude/hooks/verify.sh` documents
  as known, ungated debt. A terraform lint step would fail every PR; fixing the debt changes a
  provisioning path that cannot be exercised here. Alternative considered: gating only changed
  `.tf` files in CI — more moving parts for a directory that rarely changes. Follow-up: clean
  `tf/libvirt`, then add the template's terraform steps to `lint`.

## Risks / Trade-offs

- [Grouped Dependabot PRs bump `ansible-core` / `ansible-lint` in the venv, and no CI job installs
  `requirements.txt` (the `build` job's action brings its own ansible-lint)] → before merging a pip
  PR, rebuild the venv from it and run `cd ansible && ansible-lint` locally.
- [Weekly `gomod` PRs move `cel-go` away from the CEL version the deployed Kubernetes ships] →
  the harness only needs a CEL evaluator compatible with the policy; reviewers keep `cel-go`
  at or near the cluster's version and close bumps that run ahead of it.
- [Symlinked skills on a filesystem without symlinks] → same as the template's new repositories;
  accepted.

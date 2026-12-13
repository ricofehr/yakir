# Proposal

## Why

The repository already carries agent rules, hooks and OpenSpec skills, but they lean on the
maintainer's home configuration (the chain skills `new-task`, `post-impl-check` and `push-pr`,
the reviewers and the language agents live only there), OpenSpec skills are duplicated in three
places, nothing keeps dependencies current, and only Ansible is linted in CI. A contributor or
agent working from a fresh clone cannot run the documented workflow.

## What Changes

- `CLAUDE.md` gains the self-contained agent sections (workflow phases, diff base, development
  rules, coding style for Ansible / Shell / Terraform, specialist agents, PR discipline, no
  personal or sensitive data); every project-specific section is kept. New `AGENTS.md`,
  `.agents/rules/project.md`, `docs/agents/opencode-compat.md`, `docs/agents/antigravity-compat.md`.
- Chain skills `new-task`, `post-impl-check` (lint table adapted to this repo's CI) and
  `push-pr` committed in `.agents/skills/`; OpenSpec skills refreshed there at project scope;
  `.claude/skills/<name>` become relative links to `.agents/skills/<name>`; stale duplicate
  copies in `.opencode/skills/` and the old `/opsx` command files removed (OpenSpec 2.x installs
  skills only, read from `.agents/skills/` by opencode and Antigravity).
- Agents `quality-reviewer`, `security-reviewer`, `ansible-ic`, `shell-ic`, `terraform-ic` in the
  Claude Code, opencode and Antigravity formats.
- `.claude/settings.json` merged with the baseline permissions and a soft Stop-hook reminder;
  existing hooks and rules kept. New `.claude/scripts/base-ref`, `.claude/hooks/stop-lint-reminder.sh`.
- `.gitignore` merged with the baseline (local agent state, editor files, Ansible/Terraform lines).
- `.github/dependabot.yml`: weekly updates for GitHub Actions, pip, Terraform and Go modules,
  minor and patch grouped per ecosystem.
- `.github/workflows/lint.yml`: a `lint` job for shell scripts, the one language CI does not lint
  yet. The existing `ansible-lint.yml` and `openspec-archive.yml` are unchanged.
- README gains a "Development" section.

## Capabilities

### New Capabilities

- `agent-tooling`: how the repository equips coding agents and contributors — committed rules,
  skills and agents for every supported harness, dependency update coverage, and lint coverage
  in CI.

### Modified Capabilities

None.

## Impact

Repository tooling only: `CLAUDE.md`, `AGENTS.md`, `README.md`, `.gitignore`, `.agents/`,
`.claude/`, `.opencode/`, `docs/agents/`, `.github/`. No Ansible role, Terraform or deploy script
changes; nothing deployed changes.

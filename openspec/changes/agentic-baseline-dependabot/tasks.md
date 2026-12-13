# Tasks

## 1. Rules and docs

- [x] 1.1 Merge the template's sections into `CLAUDE.md`, keeping every project section; style table limited to Ansible, Shell, Terraform; verify no `~/.claude` or home path in it, a heading for each of workflow phases, development rules, coding style, specialist agents, PR discipline and no personal data, and that every repository path it names exists
- [x] 1.2 Add `AGENTS.md`, `.agents/rules/project.md`, `docs/agents/opencode-compat.md`, `docs/agents/antigravity-compat.md` from the template; verify they exist
- [x] 1.3 Add the "Development" section to `README.md`, adapted to this repo's workflows; verify by reading it

## 2. Skills

- [x] 2.1 Copy `new-task`, `post-impl-check`, `push-pr` into `.agents/skills/`; adapt `post-impl-check`'s lint table and CI reference to the `build` and `lint` jobs; verify by reading
- [x] 2.2 Refresh OpenSpec skills at project scope (`openspec update`) and check which harnesses read `.agents/skills/`; verify `openspec` lists the skills there
- [x] 2.3 Replace `.claude/skills/<name>` copies with relative links to `../../.agents/skills/<name>`, and remove `.opencode/skills/` copies if opencode reads `.agents/skills/`; verify every link resolves

## 3. Agents and settings

- [x] 3.1 Render `quality-reviewer`, `security-reviewer`, `ansible-ic`, `shell-ic`, `terraform-ic` in the three formats with the template renderer; verify 5 files in each agent directory
- [x] 3.2 Merge `.claude/settings.json` (template + language allow rules + Stop reminder, existing hooks kept); add executable `.claude/hooks/stop-lint-reminder.sh` and `.claude/scripts/base-ref`; verify JSON parses and `base-ref --name` prints `main`
- [x] 3.3 Merge `.gitignore` with the template base and Ansible/Terraform lines, dropping no existing line; verify `git check-ignore .claude/settings.local.json`

## 4. CI and Dependabot

- [x] 4.1 Add `.github/dependabot.yml` for github-actions, pip, terraform, gomod with weekly schedule and minor/patch groups; verify it parses as YAML and lists exactly `github-actions /`, `pip /`, `terraform /tf/libvirt`, `gomod /ansible/roles/multus/tests/networks-policy`, each weekly with a minor+patch group
- [x] 4.2 Add `.github/workflows/lint.yml` (job `lint`, shellcheck, SHA-pinned checkout); verify with `actionlint` and by running its commands locally

## 5. Verification

- [x] 5.1 Run the privacy scan on every added or changed file; verify no hit
- [x] 5.2 `openspec validate agentic-baseline-dependabot --strict` passes

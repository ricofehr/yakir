# Running Claude Code instructions in Antigravity

The rules, skills and agents loaded here were written for Claude Code. When they name
a Claude Code tool or feature, use the Antigravity equivalent:

| Claude Code | Antigravity |
|---|---|
| `Skill` tool, `/<skill-name>` | the skill with that name (same names: `new-task`, `post-impl-check`, …) |
| `Agent` / `Task` tool, `subagent_type: X` | `invoke_subagent` with agent `X` (same names: `python-ic`, `quality-reviewer`, …) |
| `AskUserQuestion` | `ask_question` |
| `/opsx:<name>` (OpenSpec, e.g. `/opsx:explore`) | the `openspec-<name>` skill from the repository's `.agents/skills/` (`/opsx-<name>` where OpenSpec generated commands) |
| `EnterPlanMode` / `ExitPlanMode` | present the plan in chat and wait for explicit approval before editing; under the OpenSpec flow the confirmed `/opsx-propose` proposal is that approval |
| `TodoWrite` | no equivalent; keep the step list in your replies |
| `Read` / `Write` / `Edit` | `read_file` / `write_file` / `edit_file` |
| `Bash`, `Glob`, `Grep` | `run_command` (search with `rg`, `grep`, `find`) |
| `WebFetch`, `WebSearch` | `search_web` |
| Stop hook (`.claude/hooks/stop-lint-reminder.sh`) | not run here: before ending a turn with changed lintable files, run the `post-impl-check` skill |

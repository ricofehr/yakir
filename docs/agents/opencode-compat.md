# Running Claude Code instructions in opencode

The rules, skills and agents loaded here were written for Claude Code. When they name
a Claude Code tool or feature, use the opencode equivalent:

| Claude Code | opencode |
|---|---|
| `Skill` tool, `/<skill-name>` | the `skill` tool with that name |
| `Agent` / `Task` tool, `subagent_type: X` | the `subagent` tool with agent `X` (same names: `python-ic`, `quality-reviewer`, …) |
| `AskUserQuestion` | the `question` tool |
| `/opsx:<name>` (OpenSpec, e.g. `/opsx:explore`) | the `openspec-<name>` skill from the repository's `.agents/skills/` (`/opsx-<name>` where OpenSpec generated commands) |
| `EnterPlanMode` / `ExitPlanMode` | present the plan in chat and wait for explicit approval before editing; under the OpenSpec flow the confirmed `/opsx-propose` proposal is that approval |
| `TodoWrite` | no equivalent; keep the step list in your replies |
| `Read`, `Edit`, `Write`, `Glob`, `Grep`, `Bash`, `WebFetch` | `read`, `edit` / `write`, `glob`, `grep`, `shell`, `webfetch` |
| Stop hook (`.claude/hooks/stop-lint-reminder.sh`) | not run here: before ending a turn with changed lintable files, run the `post-impl-check` skill |

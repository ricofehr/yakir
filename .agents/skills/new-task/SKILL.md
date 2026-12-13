---
name: new-task
description: Use when the user describes a new development task in this repository ("add", "implement", "build", "fix bug", "new feature", "let's work on") or invokes /new-task. Creates the local branch and drives this repository's OpenSpec flow - /opsx:explore, /opsx:propose, then /opsx:apply once the proposal is confirmed. Do NOT use for code review, research questions or simple Q&A.
---

# new-task — kick off a development task

This repository's own copy of the task-intake skill: it needs nothing from the user's home
directory. Rules: the repository `CLAUDE.md`. `/opsx:<name>` below means the `openspec-<name>`
skill (`/opsx:propose` → `openspec-propose`, `/opsx:apply` → `openspec-apply-change`,
`/opsx:verify` → `openspec-verify-change`); use the command form where it exists.

## Step 1 — Create the branch

```
git status --porcelain
git branch --show-current
```

- **Uncommitted changes** → stop and ask the user to commit or stash them first. Create nothing.
- **Already on a fresh task branch** (not the default branch, no commits on top of its base
  `$(.claude/scripts/base-ref)`) → reuse it and say so in one line.
- **Otherwise** pick `<type>/<kebab-summary>` (`feat`, `fix` or `chore`, summary of at most five
  words), then:

  ```
  BASE="$(.claude/scripts/base-ref --name)"
  git fetch origin
  git checkout --no-track -b <branch> "origin/$BASE"
  git config "branch.<branch>.mrbase" "$BASE"
  ```

  If the `mr` helper is installed, `mr new <branch>` does the same in a separate worktree so
  several tasks can run in parallel; it is optional.

The branch name, like everything else committed here, carries no personal data (see
`CLAUDE.md`).

## Step 2 — Explore until the requirements are agreed *(gate 1)*

Run `/opsx:explore` with the request. Investigate the codebase, compare options, ask what only
the user can answer. Write no code. If the user abandons the task, stop.

## Step 3 — Propose *(gate 2)*

1. Collision check: list OpenSpec changes other local branches add on top of their base.

   ```
   for b in $(git for-each-ref --format='%(refname:short)' refs/heads); do
     [ "$b" = "$(git branch --show-current)" ] && continue
     git diff --name-only "$(git merge-base "$b" HEAD)" "$b" -- ':/openspec/changes/' |
       sed -n "s|^openspec/changes/\([^/]*\)/specs/\(.*\)/spec.md$|$b \1 \2|p"
   done
   ```

   If a capability this change touches is listed, ask the user whether to stack on that branch
   or wait for it to merge.
2. Run `/opsx:propose`, naming the change after the branch summary. The artifacts name the files
   to touch, the patterns to follow and how to verify.
3. Show the proposal and tasks and ask the user to confirm. That confirmation is the only plan
   approval.

## Step 4 — Apply, verify, then chain

After confirmation run `/opsx:apply` straight through. Pause only for a fork the proposal did not
anticipate, a user interruption, or an action that needs the user's credentials or judgment.
When every task is done run `/opsx:verify`; fix CRITICAL issues (at most two rounds, else stop),
pass WARNING / SUGGESTION issues on to the reviewers, then invoke `post-impl-check` without
asking.

## Halt — stop and report instead of continuing

- Branch creation failed or the working tree was dirty.
- The user abandoned the requirements or rejected the proposal.
- `/opsx:verify` still reports CRITICAL after two rounds.
- The user opted out ("no chain", "don't push", "no openspec").

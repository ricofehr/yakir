---
name: push-pr
description: Finalize the current branch of this repository and push it as a GitHub PR, with the commit message and PR description rebuilt from the full diff and docs refreshed when needed. Use when the user invokes /push-pr or says "push", "open the PR", "ship it", and automatically after a clean post-impl-check. Last link of the chain - it never archives OpenSpec changes. Do NOT use for WIP pushes.
---

# push-pr — finalize and push

This repository's own copy of the last chain step: it needs nothing from the user's home
directory. Nothing follows it automatically.

## Step 1 — Gate

```
MARKER="$(git rev-parse --absolute-git-dir)/.claude-post-impl-ok"
```

Missing, or older than `git log -1 --format=%ct HEAD` → run `post-impl-check` first and continue
only if it succeeds. If the user explicitly says "skip the check", warn once and continue.

## Step 2 — Privacy scan

Before anything leaves the machine, grep the branch diff including uncommitted work
(`git diff "$(git merge-base HEAD "$(.claude/scripts/base-ref)")"` plus the untracked files of
`git ls-files --others --exclude-standard`), the OpenSpec change folder, the commit messages and the PR text you are about to write for
personal or sensitive data as `CLAUDE.md` defines it: home paths, private addresses, host names,
key prefixes. Any hit → stop and report the file and line, not the value.

## Step 3 — Docs

If the diff changes a CLI flag, an API, a config option or an infrastructure resource that a
README or `docs/` page describes, update that page in the same commit. Don't invent docs for
undocumented code.

## Step 4 — Commit

Match the style of `git log -10`. Write the message from the full branch diff: an imperative
subject of at most 72 characters, then what changed and why. Amend when HEAD is this branch's
work-in-progress commit, otherwise create a commit. Use a quoted heredoc for the message.

## Step 5 — Push

```
git push --force-with-lease -u origin "$(git branch --show-current)"
```

A rejected push → report and stop. Never `--force`.

## Step 6 — PR

- No PR yet → `gh pr create --draft --base "$(.claude/scripts/base-ref --name)" --head <branch>`.
- Then rewrite the body from the full diff with `gh pr edit <number> --body`:

  ```
  ## Summary
  - <2-4 bullets>

  ## Why
  <1-2 sentences, from the OpenSpec proposal>

  ## How to verify
  - <commands or checks>
  ```

No labels unless the user asks. Print the PR URL and the commit subject last.

## Step 7 — Archive pointer

If the branch adds or edits an OpenSpec change, say in one line that when the PR merges the
`openspec-archive` workflow archives it onto the rolling `chore/openspec-archive` PR and merges
it, once every task is checked. Never run `/opsx:archive` here. If that workflow reports a
missing `OPENSPEC_ARCHIVE_TOKEN` secret, tell the user to add a fine-grained token with
*Contents* and *Pull requests* read/write on this repository and to store it themselves, in
their own terminal (not through the agent), so it never appears in the conversation:
`gh secret set OPENSPEC_ARCHIVE_TOKEN` prompts for the value without echoing it, on any OS.
Never ask for the token or read it.

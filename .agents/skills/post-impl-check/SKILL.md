---
name: post-impl-check
description: Run linters, tests, a dev-rules pass and two parallel review agents (quality + security) on the current branch diff of this repository, fixing and iterating until clean (max 5 attempts per phase), then chain into push-pr. Use when the user says the work is "done", "ready", "let's review", invokes /post-impl-check, or automatically after /opsx:verify. Do NOT use during active implementation.
---

# post-impl-check — verify before push

This repository's own copy of the gate: it needs nothing from the user's home directory. It is
idempotent.

## Step 1 — Scope

```
BASE="$(git merge-base HEAD "$(.claude/scripts/base-ref)")"
git diff --name-only "$BASE"...HEAD
git status --porcelain
```

Bucket the changed files: Ansible (anything under `ansible/` except `ansible/collections/`),
Shell (`.sh`, plus the extensionless `up`, `deploy-to-libvirt`, `deploy-to-baremetal`), Terraform
(`.tf` under `tf/`), and OpenSpec — the changes this branch adds or edits:

```
{ git diff --name-only "$BASE" -- ':/openspec/changes/'
  git ls-files --others --exclude-standard --full-name -- ':/openspec/changes/'; } |
  sed -n 's|^openspec/changes/\([^/]*\)/.*|\1|p' | grep -vx archive | sort -u
```

## Step 2 — Lint per bucket (from the repository root)

| Bucket | Auto-fix | Verify |
|---|---|---|
| Ansible | — | `cd ansible && ansible-lint` (profile `production`; install the pinned collections first with `ansible-galaxy collection install -r requirements.yml -p ./collections`) |
| Shell | — | `git ls-files -z --cached --others --exclude-standard '*.sh' '*.bash' \| xargs -0 -r shellcheck`, `shellcheck -x deploy-to-libvirt deploy-to-baremetal .claude/scripts/base-ref`, `shellcheck -e SC1091 up`, `.github/scripts/release-test.sh` |
| Terraform | `terraform fmt -recursive tf` | `terraform fmt -check -recursive tf`, `tflint --recursive --chdir=tf --config="$PWD/.tflint.hcl"`, `terraform init -backend=false && terraform validate` in each touched directory (no `terraform` on the host, or no amd64 binary on Apple silicon: run tflint alone and report the reduced coverage) |
| OpenSpec | — | `openspec validate <change> --strict` |

CI is the reference: the `build` job of `.github/workflows/ansible-lint.yml` runs ansible-lint and
the `lint` job of `.github/workflows/lint.yml` runs the shell checks, `terraform fmt -check` and
tflint; run what they run.

Fix what the verifiers report and re-run, **at most 5 iterations per bucket**. Still failing → stop, report,
do not push. Never silence a rule (`# noqa`, `//nolint`, `# shellcheck disable`) unless it is
demonstrably wrong for that line, and say so.

## Step 3 — Tests

Run the smallest suite that exercises the diff: the off-cluster harness of each touched role that
has one (`ansible/roles/<role>/tests/*/run.sh`). Nothing here deploys: never run `./up`,
`./deploy-to-libvirt`, `./deploy-to-baremetal` or `terraform apply`. Fix and re-run, at most 5
attempts; still failing → stop and report.

## Step 4 — Dev-rules pass (inline)

Re-read the diff against the development rules in `CLAUDE.md` (Clean Architecture, SOLID, Clean
Code, KISS). Fix clear violations; list judgment calls for the user. Grep the diff, the OpenSpec
change folder and the commit messages for personal or sensitive data as `CLAUDE.md` defines it.

## Step 5 — Dual review (two subagents, in parallel)

Spawn `quality-reviewer` and `security-reviewer` **in one message** so they run concurrently, in
the foreground, without a team name. Reviewing the diff yourself does not count: you wrote it.
Their prompt gives only what their definitions cannot know: the scope (`git diff
"$BASE"...HEAD` plus uncommitted changes — let them read it), the branch's OpenSpec
`proposal.md` and delta specs as acceptance criteria (each WHEN/THEN scenario needs a test or an
explicit check, else MEDIUM), and any WARNING from `/opsx:verify`.

| Severity | Action |
|---|---|
| HIGH / MEDIUM | Fix, re-run linters and tests, tell the user what changed. |
| LOW / NIT | Ask the user before changing. |
| INFO | Mention only. |

## Step 6 — Mark success

Only when every phase is clean:

```
touch "$(git rev-parse --absolute-git-dir)/.claude-post-impl-ok"
```

The marker is per worktree and never tracked. Report one line per phase and the files auto-fixes
touched.

## Chain

- Marker written → invoke `push-pr` without asking.
- Marker not written → stop the chain, report what is unresolved, state that nothing was pushed.
- The user opted out ("just the check", "don't push") → stop here.

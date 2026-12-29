# Design

## Context

- Tags so far: `v0.9` … `v1.4`, in mixed `vX.Y` / `vX.Y.Z` style, each with a GitHub release named `Yakir vX.Y[.Z]`.
- One file per minor in `CHANGELOG/` (`CHANGELOG-1.3.md` holds `# v1.3.2`, `# v1.3.1`, `# v1.3`, newest first). Every PR since `v1.4` has appended to `CHANGELOG-1.5.md`.
- PR titles are conventional since #4. A few older merges use the default title `Merge pull request #N from ricofehr/<branch>`; for those the branch prefix (`feat/`, `fix/`) gives the type, and #35 `yakir-on-baremetal` is a feature.
- `.github/workflows/openspec-archive.yml` already does the same kind of job: a bot branch, a PR merged with `--admin` through the ruleset bypass using `OPENSPEC_ARCHIVE_TOKEN`, serialised by a `concurrency` group.
- CI lints Ansible, Shell and Terraform only. Adding a Python script would add a language, with its own linter and IC agent (`agent-tooling` spec).

## Goals / Non-Goals

**Goals:** a release per PR that is reproducible, notes that cannot be lost when two PRs merge close together, and no new language in the repository.

**Non-Goals:**
- Rewriting history so that each tag's tree holds its own notes.
- Re-tagging the legacy `vX.Y` tags.
- Release artifacts (tarballs beyond GitHub's automatic source archives).
- Signed tags.

## Decisions

### Backfill version table

The types come from the PR titles, or from the branch name for the merges left with GitHub's default title. #40 and #80
(OpenSpec-only fixes) get no release, and neither do #12, #13 and #68 (CI, #68 titled `fix(ci)`) or the `chore` PRs (#22, #58, #60-#62, #64).
From now on a CI-only fix is titled `ci:`, since a `fix(ci)` title releases a patch.

| Version | PR | Merge commit | | Version | PR | Merge commit |
|---|---|---|---|---|---|---|
| v1.5.0 | #4 gitops role | `975fc11` | | v1.19.0 | #35 yakir on bare metal | `3065dee` |
| v1.5.1 | #5 | `af50e28` | | v1.19.1 | #44 apt keyrings | `3954990` |
| v1.5.2 | #6 | `acd40fa` | | v1.19.2 | #46 Cilium single-node operator | `4c349b9` |
| v1.6.0 | #7 reloader | `e9392f5` | | v1.19.3 | #47 signing-key pinning | `55d10c2` |
| v1.7.0 | #8 reflector | `d185197` | | v1.19.4 | #49 Grafana init-chown | `e402f76` |
| v1.7.1 | #9 | `2bbfc64` | | v1.19.5 | #51 PV mount dependency | `9d0c7f1` |
| v1.8.0 | #10 DNS-01 issuer | `63d19e7` | | v1.19.6 | #53 cri-o AppArmor stacking | `5f01fa9` |
| v1.9.0 | #11 DNS-01 credential | `f55602a` | | v1.19.7 | #55 single-node capacity | `2ef5a31` |
| v1.10.0 | #14 tracing | `0abe3be` | | v1.19.8 | #66 libvirt fmt/tflint | `09e8449` |
| v1.11.0 | #16 GitLab prerequisites | `f0a1190` | | v1.20.0 | #65 cloud console | `1dfa355` |
| v1.12.0 | #18 factory apps | `1663b9f` | | v1.21.0 | #69 GitHub runners | `b253992` |
| v1.12.1 | #20 | `897207b` | | v1.21.1 | #72 Cilium MTU | `9b6ea39` |
| v1.12.2 | #21 | `d7e560f` | | v1.21.2 | #73 inotify | `3c5188a` |
| v1.13.0 | #23 NextSRE | `81a081c` | | v1.22.0 | #76 GitLab-era removal | `b0e47d1` |
| v1.14.0 | #25 | `8ffdd95` | | v1.22.1 | #77 | `d7902ea` |
| v1.14.1 | #27 Prometheus storage | `347ace6` | | v1.23.0 | #82 factory delivery | `73ce24b` |
| v1.15.0 | #28 Alertmanager ntfy | `6d16fa2` | | v1.23.1 | #86 kubelet node-ip | `bdfcc7b` |
| v1.16.0 | #30 cloud-in-k8s | `504a175` | | v1.24.0 | #89 GPU DRA | `d578718` |
| v1.16.1 | #32 | `a08bc04` | | | | |
| v1.16.2 | #34 | `bc8560a` | | | | |
| v1.17.0 | #36 pod pool | `c71f51a` | | | | |
| v1.18.0 | #37 CDI profile | `0c9a6ac` | | | | |
| v1.18.1 | #39 CDI replay | `a1a556d` | | | | |

Notes from the `chore` PRs that changed behaviour (#58 Dependabot/shell lint, #22 RFC 5737 defaults and `--manager-ips` / `--node-ips`)
go into the next release after them: #22 into v1.13.0, #58 into v1.19.8.

### Each bullet goes to the release of the PR that added it

`git log -L` / `git blame` on `CHANGELOG-1.5.md` shows which PR added each existing bullet; that PR's release gets it. Bullets of
`Merge pull request` PRs that wrote none are written from the PR body (`gh pr view N --json body`).
*Alternative:* one `v1.5.0` holding all of 1.5. Rejected: the owner asked for one release per PR.

### Backfilled tags are annotated, dated at their merge, and created after the merge

`GIT_COMMITTER_DATE="<merge date>" git tag -a vX.Y.Z <sha> -m "Yakir vX.Y.Z"`, then `gh release create vX.Y.Z --verify-tag
--title "Yakir vX.Y.Z" --notes-file <section>`, in version order, so `v1.24.0` comes last and is marked latest. The notes come from
`release.sh section vX.Y.Z`, the same code path the workflow uses. A tagged tree does not contain its own notes, because they only land
with this PR. That is accepted: the GitHub release carries them.

### The notes file is `CHANGELOG/unreleased.md`, and a release is a set difference

PRs never write a version number: parallel MRs could not know theirs. A release's notes are the bullets of `unreleased.md` at the merge
commit minus those at the previous tag's commit. The notes PR then deletes exactly those lines on the current `main`. Because of that,
a later PR that merges before the notes PR does still gets only its own bullets (spec scenario "two PRs in quick succession"), and a
`chore` PR's bullets naturally ride along with the next release.
*Alternatives:*
- The PR writes its own `# vX.Y.Z` section, checked against the predicted version. Rejected: two PRs in flight claim the same version.
- Notes generated from PR titles. Rejected: the owner wants written notes in `CHANGELOG/`.

### Bash, not Python

`.github/scripts/release.sh` with subcommands `title <commit>`, `bump <title>`, `latest`, `next <tag> <kind>`, `pending <tag> <commit>`,
`has-notes <patch>`, `notes <old> <new>`, `fold <version> <notes>` and `section <version>`. Every decision the workflows take is one of
these, so the offline test covers the selection logic; only the `gh` calls stay workflow-only. It is covered by the existing `shellcheck` job, plus `.github/scripts/release-test.sh` (fixtures in a temp dir, run in
the `lint` job), in the spirit of the roles' off-cluster `tests/*/run.sh`. One bullet is one line, so `grep -vxF` and `awk` do the job.

### Workflow shape: each run catches up

`release.yml` runs `on: push` to the default branch, with `concurrency: release` and `cancel-in-progress: false`. GitHub keeps one
pending run per group, so a newer push (an archive or notes PR merge) cancels a waiting one. Each run is therefore written to catch up,
like `openspec-archive.yml`, instead of releasing only its own push:
1. Take the highest tag. Fail if it is a legacy `vX.Y` (the backfill is not pushed yet). If that tag has no GitHub release (an earlier
   run stopped between the two), publish it first, against the tag before it.
2. `release.sh pending` walks `git rev-list --first-parent --reverse <tag>..GITHUB_SHA`, after refusing a tag that is not on that
   first-parent line (a hand-made tag off it would re-release old commits). For each commit, read the title it records (`release.sh title`:
   squash subject minus ` (#N)`, or a merge commit's first body line), never the PR's current title, which its author can rename after
   the merge. A commit that already carries a release tag is skipped. A feat/fix commit gets the next version, after a check that the tag is not on the remote, an annotated tag through the
   `git/tags` API and a release with its notes (`GITHUB_TOKEN`, `contents: write`).
3. Fold, in version order, every release newer than the newest one whose section the changelog already holds, from the release's
   own body, on a fresh branch from `main` named after the run (`chore/release-notes-<version>-<run id>-<attempt>`: a predictable name
   could be taken by a fork PR, and moving an old branch over merged workflow changes needs a Workflows permission). Close the notes PRs
   of earlier runs that never merged. Refuse the commit if it touches anything outside `CHANGELOG/`, then open the
   `chore(release): notes of …` PR and merge it with `--squash --admin --match-head-commit` using `OPENSPEC_ARCHIVE_TOKEN`. Its title is
   a `chore`, so the run it triggers releases nothing.
The repository squash-merges with `squash_merge_commit_title: PR_TITLE` (set for this change: with the former `COMMIT_OR_PR_TITLE` a
single-commit PR recorded its commit subject, which the `release-notes` check never judged). Rebase merges stay allowed by the owner's
choice: they put each commit on the first-parent line, so each feat/fix commit of such a PR is released on its own. Squash is the
expected way.

`release-notes.yml` runs `on: pull_request` (opened, edited, synchronize, reopened) with read-only permissions and no secret. It checks
out the **base** commit, so the PR cannot change the `release.sh bump` rule that judges it, and fails a feat, fix or breaking PR whose
files API diff adds no `- ` line to `CHANGELOG/unreleased.md` (`release.sh has-notes`). It is a hygiene check, not a security
boundary: a PR can edit the workflow file it runs.

## Risks / Trade-offs

- [Reusing `OPENSPEC_ARCHIVE_TOKEN` for a second purpose] → Its name no longer says everything it does. Renaming it means owner-only
  token steps; the workflow comments say what it is used for.
- [A feature PR merges before the backfill tags are pushed] → The run fails on the legacy `v1.4` tag and releases nothing; once the
  backfill is pushed, the next run catches that PR up. Push the backfill right after this PR merges anyway.
- [The notes PR fails to merge (ruleset change, token expired, a conflict with a PR merged in the same seconds)] → The tag and the
  release already exist and the run goes red. The next run (or a re-run) skips the tagged commit and folds the missing section again.
  The bullets left in `unreleased.md` are not released twice: the set difference against the previous tag excludes them.
- [Two PRs add the very same bullet text] → The fold's `grep -vxF` removes both copies, so the second PR's bullet is lost before its
  release. Unlikely with descriptive bullets; reword a duplicate.
- [Someone edits a released bullet that is still in `unreleased.md`] → The edited line reads as new in the next release. The window is
  short (until the notes PR merges).

## Migration Plan

1. With the owner's go, push the 41 backfill tags (20 minors, 21 patches) and create their releases in version order (task group 5).
2. Merge this PR (a `ci` title, so it releases nothing; its run finds nothing pending and every section already folded).
3. Rollback: `gh release delete vX.Y.Z --cleanup-tag` per tag, and revert this PR.

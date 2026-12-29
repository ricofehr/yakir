# Tasks

## 1. Release script

- [x] 1.1 Write `.github/scripts/release.sh` (Google Shell Style, `set -euo pipefail`) with subcommands `title <commit>` (the title a squash or merge commit records), `pending <tag> <commit>` (unreleased feat/fix commits of the first-parent line, refusing a tag off it), `has-notes <patch>`, `bump <title>` (prints `major|minor|patch|none`), `next <tag> <kind>` (prints `vX.Y.Z`, a legacy `vX.Y` read as `.0`), `notes <old-file> <new-file>` (bullets of new not in old, grouped under `### Improvement` / `### Bug Fix`), `fold <version> <notes-file>` (prepends the section to `CHANGELOG/CHANGELOG-X.Y.md`, creating it if needed, and deletes the same lines from `CHANGELOG/unreleased.md`) and `section <version>` (prints one release's section). Verify with `shellcheck -x .github/scripts/release.sh`.
- [x] 1.2 Write `.github/scripts/release-test.sh`, which runs each subcommand in a temp dir against fixtures covering every scenario of the `release-management` spec (feat/fix/breaking/chore titles, squash and merge commit titles, the first-parent walk, a legacy tag refused, a new minor and a patch fold, two PRs in quick succession, an empty-notes fallback). Verify that it passes locally and is shellcheck-clean.
- [x] 1.3 Add a step to the `lint` job of `.github/workflows/lint.yml` that runs `release-test.sh`. Verify the job's YAML with `actionlint` (or `yamllint` if actionlint is missing).

## 2. Changelog split

- [x] 2.1 For every bullet of `CHANGELOG/CHANGELOG-1.5.md`, find the PR that added it (`git log --format='%h %s' -L` / `git blame` on the file) and record the release it belongs to from the design's version table. Verify that every bullet is assigned and none is lost (count before = count after).
- [x] 2.2 Write `CHANGELOG/CHANGELOG-1.5.md` … `CHANGELOG-1.24.md`, one per minor, with `# vX.Y.Z` sections newest first in the existing format. Write bullets from `gh pr view N --json title,body` for releases left without one (the `Merge pull request` PRs and the fixes that wrote none), and put #22's notes in v1.13.0 and #58's in v1.19.8. Verify that `release.sh section vX.Y.Z` prints a non-empty section for each of the 41 versions of the table.
- [x] 2.3 Create `CHANGELOG/unreleased.md` with the `# Unreleased` / `## Changes by Kind` / `### Improvement` / `### Bug Fix` skeleton and no bullet. Verify that `release.sh notes` on it against itself prints nothing.

## 3. Workflows

- [x] 3.1 Write `.github/workflows/release.yml` as in the design (push to the default branch, `concurrency: release`, PR lookup by merge commit, bump, tag-exists guard, annotated tag and `gh release create` with `GITHUB_TOKEN`, then the `chore(release): notes of vX.Y.Z` PR merged with `--squash --admin --match-head-commit` using `OPENSPEC_ARCHIVE_TOKEN`). Actions pinned by SHA like `openspec-archive.yml`, top-level `permissions: {}`, the PR title only through `env`. Verify with `actionlint`.
- [x] 3.2 Write `.github/workflows/release-notes.yml` (`pull_request` opened/edited/synchronize/reopened, `pull-requests: read`, no checkout of PR code), failing a feat/fix/breaking PR whose files API diff adds no `- ` line to `CHANGELOG/unreleased.md`. Verify with `actionlint`, and on this PR (a `chore`) that the check passes.

## 4. Documentation and agent rules

- [x] 4.1 Add a "Releases" section to `README.md`: versioning from PR titles, notes in `CHANGELOG/unreleased.md`, what the workflow does, where to find past notes. Verify that it names the same files and rules as the spec.
- [x] 4.2 Add to `CLAUDE.md` (PR discipline) and to `.agents/skills/push-pr/SKILL.md` the rule that every feat/fix PR adds its bullets to `CHANGELOG/unreleased.md` and never writes a version number. Remove any instruction to append to `CHANGELOG-1.5.md`. Verify with `grep -rn 'CHANGELOG-1.5' CLAUDE.md AGENTS.md .agents .claude docs` (no hit).
- [x] 4.3 Add the release to the AI workflow of this repository: in `CLAUDE.md` "Workflow phases", a step after the merge (the `release` workflow tags, releases and folds the notes; the agent checks after each merge that the tag, the release and the notes PR came out, and reports a red run), and in `.agents/skills/push-pr/SKILL.md` the PR title's type chosen deliberately since it sets the bump (`feat!:` for a breaking change). Verify that both files describe the same steps as the spec.

## 5. Backfill (before this PR merges, with the owner's go)

- [x] 5.1 Pull `main`, then for each row of the design's table, in version order, create the annotated tag dated at its merge (`GIT_COMMITTER_DATE`), and verify with `git tag -l 'v1.*.*' | wc -l` (41 new tags) and that `git rev-list -n1 vX.Y.Z` matches the table.
- [x] 5.2 Push the tags, create each GitHub release `Yakir vX.Y.Z` from `release.sh section vX.Y.Z` in version order, and verify with `gh release list` that 41 releases exist and `v1.24.0` is Latest.
- [x] 5.3 Tick the tasks of this group in this PR before it merges (the backfill ran first, so no separate tick PR), so the archive workflow archives the change on merge.

## Workflow follow-up

- Separate MR in `ricofehr/claude-user-settings` (`~/.claude`): make the global workflow (`CLAUDE.md` phases, `push-pr`, `new-repo`) release on merge in every repository that carries `.github/workflows/release.yml`, with that workflow, `release-notes.yml` and `release.sh` kept there as the verbatim source, as `openspec-archive.yml` is.

- The `openspec-archive` workflow archives `release-history` once group 5 is ticked.
- The next feat/fix PR (the v2.0.0 removal, titled `feat!:`) is the first release cut by the workflow; check that its tag, release and notes PR come out as specified.

# Proposal

## Why

Nothing has been tagged since `v1.4` (2026-09-19): about fifty PRs, among them nineteen features and the whole bare-metal path,
sit in one unreleased `CHANGELOG/CHANGELOG-1.5.md`. Nobody can say which version a cluster runs or point at a known-good release.
The libvirt/Vagrant removal coming next is a breaking `v2.0.0`, so the 1.x history has to be cut into releases first, and every
later merge has to release itself, or the gap simply reopens.

## What Changes

- Cut the history since `v1.4` into one release per PR. `feat` PRs, and #76 (GitLab-era removal), bump the minor version; `fix` PRs bump the patch.
  `chore`, `ci`, dependency and OpenSpec-only PRs get no release; their notes go into the next one. That makes `v1.5.0` … `v1.24.0` (table in design.md).
- From now on, tags are full `vX.Y.Z`, and a new minor starts at `.0`. The old `v1.4`-style tags stay as they are.
- Split `CHANGELOG/CHANGELOG-1.5.md` into one file per minor, `CHANGELOG-1.5.md` … `CHANGELOG-1.24.md`, in the existing
  `# vX.Y.Z` / `## Changes by Kind` / `### Improvement|Bug Fix` format. PRs that wrote no notes get bullets written from their description.
- Add `CHANGELOG/unreleased.md`: every PR adds its release notes there instead of to a versioned file.
- Add a `release` workflow. When a PR merges into `main`, it reads the PR title (`feat` → minor, `fix` → patch, `type!:` → major,
  anything else → none), tags the merge commit, publishes a GitHub release made of the notes added since the previous tag, and
  moves those notes into `CHANGELOG-X.Y.md` through a bot PR merged without review, as the OpenSpec archive workflow does.
- Add a `release-notes` check: a `feat` or `fix` PR that adds nothing to `CHANGELOG/unreleased.md` goes red.
- After this PR merges, and with the owner's go (the repository is public), push the annotated tags `v1.5.0` … `v1.24.0` on the merge commits and create their GitHub releases.
- Document the convention in `README.md` and in the agent rules (`CLAUDE.md`, the `push-pr` skill).

## Capabilities

### New Capabilities

- `release-management`: how the repository is versioned and released, covering version numbers derived from PR titles, release notes
  in `CHANGELOG/`, tags and GitHub releases cut automatically on merge, and the check that keeps notes from being forgotten.

### Modified Capabilities

None.

## Impact

- Branch: `chore/release-history`.
- New: `.github/workflows/release.yml`, `.github/workflows/release-notes.yml`, `.github/scripts/release.sh` and its off-line test
  `.github/scripts/release-test.sh` (shellcheck covers both through the `lint` job, which also runs the test), `CHANGELOG/unreleased.md`,
  `CHANGELOG/CHANGELOG-1.6.md` … `CHANGELOG-1.24.md`.
- Changed: `CHANGELOG/CHANGELOG-1.5.md` (now only v1.5.x), `.github/workflows/lint.yml` (runs the test), `README.md`, `CLAUDE.md`,
  `.agents/skills/push-pr/SKILL.md`.
- The workflow reuses the existing `OPENSPEC_ARCHIVE_TOKEN` secret to open and merge the notes PR (`GITHUB_TOKEN` cannot open PRs here),
  and `GITHUB_TOKEN` (`contents: write`) for tags and releases.
- No Ansible, Terraform or cluster change. The live cluster is unaffected.

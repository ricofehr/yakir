# release-management Specification

## Purpose
Defines how yakir is versioned and released: version numbers derived from the merged PR's title, release notes kept in
`CHANGELOG/`, and tags plus GitHub releases cut automatically when a PR merges.

## Requirements

### Requirement: Version bump follows the PR title
Each PR merged into the default branch SHALL bump the version by the conventional type of its title as the merge commit records it:
the squash subject without ` (#N)`, or the first body line of a merge commit. `<type>!:` means major, `feat` minor, `fix` patch; any
other type, or none, SHALL produce no release. A rename after the merge SHALL change nothing.

#### Scenario: Feature PR
- **WHEN** a PR titled `feat(gpu): GPUs as DRA devices` merges while the latest release is `v1.24.0`
- **THEN** the merge commit is released as `v1.25.0`

#### Scenario: Fix PR
- **WHEN** a PR titled `fix(k8s): pin every kubelet's node address` merges while the latest release is `v1.25.0`
- **THEN** the merge commit is released as `v1.25.1`

#### Scenario: Breaking PR
- **WHEN** a PR titled `feat!: bare metal only` merges while the latest release is `v1.25.1`
- **THEN** the merge commit is released as `v2.0.0`

#### Scenario: Chore PR
- **WHEN** a PR titled `chore(deps): bump actions/checkout` merges
- **THEN** no tag and no release are created

#### Scenario: Title renamed after the merge
- **WHEN** a merged `chore: typo` PR is renamed `feat!: …` before its release run starts
- **THEN** the run reads `chore: typo` from the merge commit and releases nothing

### Requirement: Release versions are full semantic versions
Every release SHALL be tagged `vX.Y.Z` with an annotated tag on the PR's merge commit. The first release of a minor or a major SHALL use patch `0`.
The release SHALL be computed from the highest existing tag. A run SHALL fail without tagging while that tag is a legacy `vX.Y` one, or
when the computed tag already exists on the remote.

#### Scenario: Legacy tag still the highest
- **WHEN** the highest tag is the legacy `v1.4` (the backfill is not pushed yet) and a `fix` PR merges
- **THEN** the run fails, names the backfill, and creates no tag

#### Scenario: Tag already taken
- **WHEN** the computed version's tag already exists on the remote
- **THEN** the run fails and creates no tag and no release for that commit

### Requirement: PRs carry their release notes in the unreleased file
A PR's release notes SHALL be added as single-line bullets under `### Improvement` or `### Bug Fix` in `CHANGELOG/unreleased.md`.
A `feat`, `fix` or breaking PR that adds no bullet there SHALL fail the `release-notes` check. Other PRs MAY add bullets.

#### Scenario: Feature PR without notes
- **WHEN** a PR titled `feat: …` changes no line of `CHANGELOG/unreleased.md`
- **THEN** the `release-notes` check fails and names the file to edit

#### Scenario: Chore PR with notes
- **WHEN** a `chore` PR adds a bullet to `CHANGELOG/unreleased.md` and merges
- **THEN** no release is created, and the bullet appears in the next release's notes

### Requirement: A release publishes the notes added since the previous release
The GitHub release SHALL contain every bullet of `CHANGELOG/unreleased.md` at the merge commit that was not there at the previous
release's commit, grouped under its section. A release with no new bullet SHALL fall back to the PR title as its only bullet.

#### Scenario: Two PRs merged in quick succession
- **WHEN** feature PR A and fix PR B merge one after the other before A's notes have been moved out of `unreleased.md`
- **THEN** A's release lists only A's bullets, and B's release lists only B's bullets

### Requirement: A missed or failed release run is made good by the next one
Each run SHALL release, in merge order, every feat/fix commit on the default branch's first-parent history since the latest release
tag that carries no release tag yet, and SHALL fold every release newer than the newest one the changelog already holds. A commit
SHALL never get two releases, and a run SHALL refuse a latest tag that is not on the default branch's first-parent line.

#### Scenario: A waiting run is cancelled
- **WHEN** fix PR B's run is waiting behind feature PR A's and a later push to the default branch cancels it
- **THEN** the run of that later push releases B with its own version and notes, after A

#### Scenario: Latest tag placed off the merge line
- **WHEN** the highest tag points at a commit that is not on the default branch's first-parent line
- **THEN** the run fails and releases nothing

#### Scenario: Re-run after a failure
- **WHEN** a run tagged and released `v1.25.0` and then failed to merge its notes PR, and the run is re-run
- **THEN** no second release is cut for that commit, and `v1.25.0`'s notes are folded

### Requirement: Released notes move into the minor's changelog file
After a release `vX.Y.Z`, its bullets SHALL be removed from `CHANGELOG/unreleased.md` and prepended as a `# vX.Y.Z` section
(`## Changes by Kind`, then `### Improvement` / `### Bug Fix`) to `CHANGELOG/CHANGELOG-X.Y.md`, creating that file for a new minor.
The move SHALL land through a `chore(release)` PR merged without review, which itself releases nothing.

#### Scenario: New minor
- **WHEN** `v1.25.0` is released
- **THEN** `CHANGELOG/CHANGELOG-1.25.md` starts with `# v1.25.0` followed by its bullets, and those bullets are gone from `unreleased.md`

#### Scenario: Patch of an existing minor
- **WHEN** `v1.25.1` is released
- **THEN** `# v1.25.1` and its bullets are inserted at the top of `CHANGELOG/CHANGELOG-1.25.md`, above `# v1.25.0`

### Requirement: History since v1.4 is released per PR
Every `feat` PR merged after `v1.4`, plus the GitLab-era removal (#76), SHALL have its own minor release. Every `fix` PR SHALL have its
own patch release, except fixes that touch only OpenSpec artifacts or CI workflows. Each release SHALL have a section in `CHANGELOG/CHANGELOG-1.Y.md`,
an annotated tag on the merge commit and a GitHub release. The versions run from `v1.5.0` to `v1.24.0`.

#### Scenario: Looking up a past PR
- **WHEN** an operator looks for the release of PR #86 (kubelet node address)
- **THEN** `CHANGELOG/CHANGELOG-1.23.md` has a `# v1.23.1` section, tag `v1.23.1` points at that PR's merge commit, and a GitHub release `v1.23.1` exists

#### Scenario: Latest release after the backfill
- **WHEN** the backfill is complete
- **THEN** `v1.24.0` is the highest tag and is marked as the latest GitHub release

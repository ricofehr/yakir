#!/usr/bin/env bash
#
# Off-line test of release.sh: every scenario of the release-management spec
# that the script owns, against fixtures in a temp dir. No network, no tags
# pushed; the git repository it tags is a throwaway one.

set -euo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/release.sh"
readonly SCRIPT
failures=0

check() {
  local name="$1" want="$2" got="$3"
  if [[ "${got}" == "${want}" ]]; then
    echo "ok   ${name}"
  else
    echo "FAIL ${name}"
    diff <(printf '%s\n' "${want}") <(printf '%s\n' "${got}") || true
    failures=$((failures + 1))
  fi
}

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
cd "${work}"
export CHANGELOG_DIR="${work}/CHANGELOG"
mkdir -p "${CHANGELOG_DIR}"

# --- bump ----------------------------------------------------------------
check "bump feat" minor "$("${SCRIPT}" bump 'feat(gpu): GPUs as DRA devices')"
check "bump fix" patch "$("${SCRIPT}" bump "fix(k8s): pin every kubelet's node address")"
check "bump breaking" major "$("${SCRIPT}" bump 'feat!: bare metal only')"
check "bump breaking fix" major "$("${SCRIPT}" bump 'fix(cni)!: drop flannel')"
check "bump chore" none "$("${SCRIPT}" bump 'chore(deps): bump actions/checkout')"
check "bump no type" none "$("${SCRIPT}" bump 'Merge pull request #35 from someone/branch')"
check "bump feature word" none "$("${SCRIPT}" bump 'feature: not a conventional type')"

# --- next / latest -------------------------------------------------------
check "next minor" v1.25.0 "$("${SCRIPT}" next v1.24.0 minor)"
check "next patch" v1.25.1 "$("${SCRIPT}" next v1.25.0 patch)"
check "next major" v2.0.0 "$("${SCRIPT}" next v1.25.1 major)"

git init --quiet repo
(
  cd repo
  git -c user.name=t -c user.email=t@example.com commit --quiet --allow-empty -m init
  for tag in v1.3 v1.3.2 v1.4 v1.10.0 v1.9.3 not-a-release v2; do git tag "${tag}"; done
  check "latest sorts versions" v1.10.0 "$("${SCRIPT}" latest)"

  commit() { git -c user.name=t -c user.email=t@example.com commit --quiet --allow-empty -m "$1" -m "${2:-}"; }
  commit "feat(gpu): GPUs as DRA devices (#89)"
  check "title of a squash merge" "feat(gpu): GPUs as DRA devices" "$("${SCRIPT}" title HEAD)"
  commit "Merge pull request #35 from someone/one-node" "feat(baremetal): one all-in-one node"
  check "title of a merge commit" "feat(baremetal): one all-in-one node" "$("${SCRIPT}" title HEAD)"
  commit "Merge pull request #1 from x/y (#7)" "feat!: posing as a merge"
  check "title of a squash posing as a merge" "Merge pull request #1 from x/y" "$("${SCRIPT}" title HEAD)"
  commit "fix: no number in the subject"
  check "title without a PR number" "fix: no number in the subject" "$("${SCRIPT}" title HEAD)"

  # pending: the first-parent line after a release, as the workflow walks it.
  git tag v3.0.0
  git checkout --quiet -b side
  commit "feat: side work, not on the first-parent line"
  side="$(git rev-parse HEAD)"
  git checkout --quiet -
  git -c user.name=t -c user.email=t@example.com merge --quiet --no-ff side \
    -m "Merge pull request #2 from x/side" -m "feat: merged feature"
  merge="$(git rev-parse HEAD)"
  commit "chore(release): notes of v3.0.0 (#3)"
  commit "fix: tagged by hand (#4)"
  git tag v2.9.9
  commit "fix: another (#5)"
  last="$(git rev-parse HEAD)"
  check "pending walks the first-parent line" "${merge}	minor	feat: merged feature
${last}	patch	fix: another" "$("${SCRIPT}" pending v3.0.0 HEAD)"
  check "pending of an old run is empty" "" "$("${SCRIPT}" pending v2.9.9 "${merge}")"
  git tag v3.1.0 "${side}"
  if "${SCRIPT}" pending v3.1.0 HEAD >/dev/null 2>&1; then
    check "pending refuses a tag off the line" refused accepted
  else
    check "pending refuses a tag off the line" refused refused
  fi
)

# --- has-notes ------------------------------------------------------------
printf '@@ -5,2 +5,3 @@\n ### Improvement\n \n+- a new bullet\n' >added.patch
printf '@@ -5,3 +5,2 @@\n ### Improvement\n-- a removed bullet\n+\n' >removed.patch
if "${SCRIPT}" has-notes added.patch; then got=yes; else got=no; fi
check "has-notes on an added bullet" yes "${got}"
if "${SCRIPT}" has-notes removed.patch; then got=yes; else got=no; fi
check "has-notes on a removed bullet" no "${got}"
: >empty.patch
if "${SCRIPT}" has-notes empty.patch; then got=yes; else got=no; fi
check "has-notes on no diff" no "${got}"

# --- notes ---------------------------------------------------------------
cat >old.md <<'EOF'
# Unreleased

## Changes by Kind

### Improvement

- feature A

### Bug Fix

EOF
cat >new.md <<'EOF'
# Unreleased

## Changes by Kind

### Improvement

- feature A
- feature B

### Bug Fix

- fix C
EOF
check "notes since previous release" "## Changes by Kind

### Improvement

- feature B

### Bug Fix

- fix C" "$("${SCRIPT}" notes old.md new.md)"

check "notes with nothing new" "" "$("${SCRIPT}" notes new.md new.md)"
check "notes fallback on a fix" "## Changes by Kind

### Bug Fix

- fix(k8s): pin it" "$("${SCRIPT}" notes new.md new.md patch 'fix(k8s): pin it')"
check "notes fallback on a feat" "## Changes by Kind

### Improvement

- feat: thing" "$("${SCRIPT}" notes new.md new.md minor 'feat: thing')"
check "notes without a previous file" "## Changes by Kind

### Improvement

- feature A" "$("${SCRIPT}" notes missing.md old.md)"

# --- fold: new minor, then a patch, then two PRs in quick succession ------
cp new.md "${CHANGELOG_DIR}/unreleased.md"
"${SCRIPT}" notes old.md new.md >notes-1.25.0.md
"${SCRIPT}" fold v1.25.0 notes-1.25.0.md
check "fold creates the minor file" "# v1.25.0

## Changes by Kind

### Improvement

- feature B

### Bug Fix

- fix C" "$(cat "${CHANGELOG_DIR}/CHANGELOG-1.25.md")"
check "fold empties released bullets" "# Unreleased

## Changes by Kind

### Improvement

- feature A

### Bug Fix" "$(cat "${CHANGELOG_DIR}/unreleased.md")"

# PR A (feat) and PR B (fix) merge before A's notes PR: unreleased.md at B's
# merge commit still holds A's bullet.
at_tag_v1_25_0="new.md"
cat >at-a.md <<'EOF'
### Improvement

- feature A
- feature B
- feature D

### Bug Fix

- fix C
EOF
cat >at-b.md <<'EOF'
### Improvement

- feature A
- feature B
- feature D

### Bug Fix

- fix C
- fix E
EOF
"${SCRIPT}" notes "${at_tag_v1_25_0}" at-a.md >notes-1.26.0.md
"${SCRIPT}" notes at-a.md at-b.md >notes-1.26.1.md
check "quick succession: A has only A" "## Changes by Kind

### Improvement

- feature D" "$(cat notes-1.26.0.md)"
check "quick succession: B has only B" "## Changes by Kind

### Bug Fix

- fix E" "$(cat notes-1.26.1.md)"

"${SCRIPT}" fold v1.26.0 notes-1.26.0.md
"${SCRIPT}" fold v1.26.1 notes-1.26.1.md
check "fold patch goes on top" "# v1.26.1" "$(head -n 1 "${CHANGELOG_DIR}/CHANGELOG-1.26.md")"
check "section of the patch" "## Changes by Kind

### Bug Fix

- fix E" "$("${SCRIPT}" section v1.26.1)"
check "section of the minor below it" "## Changes by Kind

### Improvement

- feature D" "$("${SCRIPT}" section v1.26.0)"
check "section of an unknown version" "" "$("${SCRIPT}" section v1.26.9)"

# --- refusals ------------------------------------------------------------
for tag in v1.x v1.4; do
  if "${SCRIPT}" next "${tag}" minor 2>/dev/null; then
    check "next refuses ${tag}" refused accepted
  else
    check "next refuses ${tag}" refused refused
  fi
done
: >empty.md
if "${SCRIPT}" fold v1.27.0 empty.md 2>/dev/null; then
  check "fold refuses empty notes" refused accepted
else
  check "fold refuses empty notes" refused refused
fi

# --- the first release, in a repository with no tag yet --------------------
check "next with no tag, minor" v0.1.0 "$("${SCRIPT}" next "" minor)"
check "next with no tag, patch" v0.1.0 "$("${SCRIPT}" next "" patch)"
check "next with no tag, major" v0.1.0 "$("${SCRIPT}" next "" major)"
(
  mkdir untagged && cd untagged && git init --quiet
  ucommit() { git -c user.name=t -c user.email=t@example.com commit --quiet --allow-empty -m "$1"; }
  ucommit "chore: bootstrap repository"
  check "latest with no tag" "" "$("${SCRIPT}" latest)"
  check "no tag, chore pushed: nothing" "" "$("${SCRIPT}" pending "" HEAD)"
  ucommit "feat: an older feature (#1)"
  ucommit "fix: the pushed fix (#2)"
  check "no tag: only the pushed commit" "$(git rev-parse HEAD)	patch	fix: the pushed fix" \
    "$("${SCRIPT}" pending "" HEAD)"
)

# --- fold in a repository with no changelog yet ------------------------------
printf '## Changes by Kind\n\n### Improvement\n\n- first\n' >notes-0.1.0.md
CHANGELOG_DIR=fresh/CHANGELOG "${SCRIPT}" fold v0.1.0 notes-0.1.0.md
check "fold creates the changelog folder" "# v0.1.0" "$(head -n 1 fresh/CHANGELOG/CHANGELOG-0.1.md)"

if ((failures > 0)); then
  echo "${failures} failure(s)"
  exit 1
fi
echo "all passed"

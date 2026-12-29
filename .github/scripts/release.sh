#!/usr/bin/env bash
#
# Release helpers shared by the release workflow and the operator.
#
#   release.sh title <commit>              -> the PR title a merge commit carries
#   release.sh bump <pr-title>             -> major | minor | patch | none
#   release.sh latest                      -> highest vX.Y[.Z] tag of the repository
#   release.sh next <tag> <kind>           -> vX.Y.Z after <tag> for a <kind> bump; refuses a
#                                             legacy vX.Y tag (backfill the history first);
#                                             an empty <tag> (no release yet) gives v0.1.0
#   release.sh pending <tag> <commit>      -> "<commit>\t<kind>\t<title>" per feat/fix commit of the
#                                             first-parent line after <tag> up to <commit> that
#                                             carries no release tag; refuses a <tag> off that line;
#                                             with an empty <tag>, <commit> alone is considered
#   release.sh has-notes <patch>           -> succeeds when the diff adds a "- " bullet
#   release.sh notes <old> <new> [<kind> <title>]
#                                          -> bullets of <new> absent from <old>, by section;
#                                             with <kind> and <title>, the title stands in
#                                             when nothing is new
#   release.sh fold <version> <notes-file> -> prepend the release to CHANGELOG-X.Y.md and
#                                             drop its bullets from unreleased.md
#   release.sh section <version>           -> one release's section of CHANGELOG-X.Y.md
#
# CHANGELOG_DIR (default: CHANGELOG) locates the changelog files. One bullet is
# one line starting with "- " under a "### <kind>" heading.

set -euo pipefail

readonly CHANGELOG_DIR="${CHANGELOG_DIR:-CHANGELOG}"
readonly UNRELEASED="${CHANGELOG_DIR}/unreleased.md"
readonly TAG_RE='^v([0-9]+)\.([0-9]+)(\.([0-9]+))?$'
readonly FULL_RE='^v([0-9]+)\.([0-9]+)\.([0-9]+)$'

die() {
  echo "release.sh: $*" >&2
  exit 1
}

# A squash merge's subject is the title plus " (#N)"; a merge commit's
# subject is "Merge pull request #N from ...", its body's first line the title.
cmd_title() {
  local commit="$1" subject
  subject="$(git log -1 --format=%s "${commit}")"
  # Anchored to the whole subject: a squashed commit named like a merge ends in " (#N)".
  if [[ "${subject}" =~ ^Merge\ pull\ request\ \#[0-9]+\ from\ [^[:space:]]+$ ]]; then
    git log -1 --format=%b "${commit}" | awk 'NF { print; exit }'
  else
    echo "${subject% (#[0-9]*)}"
  fi
}

cmd_bump() {
  local title="$1"
  local re='^([a-z]+)(\([^)]*\))?(!)?: '
  if [[ ! "${title}" =~ ${re} ]]; then
    echo none
  elif [[ -n "${BASH_REMATCH[3]}" ]]; then
    echo major
  elif [[ "${BASH_REMATCH[1]}" == feat ]]; then
    echo minor
  elif [[ "${BASH_REMATCH[1]}" == fix ]]; then
    echo patch
  else
    echo none
  fi
}

cmd_latest() {
  git tag --list 'v[0-9]*' | { grep -E "${TAG_RE}" || true; } | sort -V | tail -n 1
}

cmd_next() {
  local tag="$1" kind="$2"
  case "${kind}" in major | minor | patch) ;; *) die "unknown bump kind: ${kind}" ;; esac
  if [[ -z "${tag}" ]]; then
    echo "v0.1.0"
    return
  fi
  [[ "${tag}" =~ ${FULL_RE} ]] || die "not a vX.Y.Z release tag: ${tag}"
  local major="${BASH_REMATCH[1]}" minor="${BASH_REMATCH[2]}" patch="${BASH_REMATCH[3]}"
  case "${kind}" in
    major) echo "v$((major + 1)).0.0" ;;
    minor) echo "v${major}.$((minor + 1)).0" ;;
    patch) echo "v${major}.${minor}.$((patch + 1))" ;;
  esac
}

cmd_pending() {
  local tag="$1" head="$2" commit title kind
  if [[ -z "${tag}" ]]; then
    # No release yet: the pushed commit may start them, older history never.
    title="$(cmd_title "${head}")"
    kind="$(cmd_bump "${title}")"
    [[ "${kind}" == none ]] || printf '%s\t%s\t%s\n' "$(git rev-parse "${head}^{commit}")" "${kind}" "${title}"
    return 0
  fi
  # An old run's commit, already behind the latest release: nothing to do.
  git merge-base --is-ancestor "${head}" "${tag}" && return 0
  grep -qxF "$(git rev-parse "${tag}^{commit}")" < <(git rev-list --first-parent "${head}") ||
    die "${tag} is not on the first-parent line of ${head}; refusing to guess what is released"
  for commit in $(git rev-list --first-parent --reverse "${tag}..${head}"); do
    grep -qE '^v[0-9]+\.[0-9]+\.[0-9]+$' < <(git tag --points-at "${commit}") && continue
    title="$(cmd_title "${commit}")"
    kind="$(cmd_bump "${title}")"
    [[ "${kind}" == none ]] || printf '%s\t%s\t%s\n' "${commit}" "${kind}" "${title}"
  done
}

cmd_has_notes() {
  grep -qE '^\+- ' "$1"
}

# Prints "## Changes by Kind" then each section holding a new bullet, in the
# order of <new>. A missing <old> counts as empty.
cmd_notes() {
  local old="$1" new="$2" kind="${3:-}" title="${4:-}"
  local out
  out="$(awk '
    FILENAME == ARGV[1] { if (/^- /) seen[$0] = 1; next }
    /^### / { section = $0; next }
    /^- / && section != "" && !($0 in seen) && !($0 in done) {
      if (!(section in bullets)) order[++n] = section
      bullets[section] = bullets[section] $0 "\n"
      done[$0] = 1
    }
    END {
      if (n == 0) exit
      printf "## Changes by Kind\n"
      for (i = 1; i <= n; i++) printf "\n%s\n\n%s", order[i], bullets[order[i]]
    }' <(cat "${old}" 2>/dev/null || true) "${new}")"
  if [[ -z "${out}" && -n "${title}" ]]; then
    local heading="Improvement"
    [[ "${kind}" == patch ]] && heading="Bug Fix"
    out="$(printf '## Changes by Kind\n\n### %s\n\n- %s\n' "${heading}" "${title}")"
  fi
  [[ -z "${out}" ]] || printf '%s\n' "${out}"
}

changelog_of() {
  local version="$1"
  [[ "${version}" =~ ${FULL_RE} ]] || die "not a vX.Y.Z version: ${version}"
  echo "${CHANGELOG_DIR}/CHANGELOG-${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.md"
}

cmd_fold() {
  local version="$1" notes="$2" file tmp
  file="$(changelog_of "${version}")"
  [[ -s "${notes}" ]] || die "no notes to fold into ${file}"
  mkdir -p "${CHANGELOG_DIR}"
  tmp="$(mktemp)"
  {
    printf '# %s\n\n' "${version}"
    cat "${notes}"
    if [[ -s "${file}" ]]; then
      printf '\n'
      cat "${file}"
    fi
  } >"${tmp}"
  mv "${tmp}" "${file}"
  if [[ -f "${UNRELEASED}" ]]; then
    tmp="$(mktemp)"
    grep -vxF -f <(grep '^- ' "${notes}") "${UNRELEASED}" >"${tmp}" || true
    mv "${tmp}" "${UNRELEASED}"
  fi
}

cmd_section() {
  local version="$1" file
  file="$(changelog_of "${version}")"
  [[ -f "${file}" ]] || die "no changelog file ${file}"
  awk -v head="# ${version}" '
    $0 == head { on = 1; next }
    on && /^# v/ { exit }
    on { lines[++n] = $0 }
    END {
      first = 1; while (first <= n && lines[first] == "") first++
      last = n; while (last >= first && lines[last] == "") last--
      for (i = first; i <= last; i++) print lines[i]
    }' "${file}"
}

main() {
  local cmd="${1:-}"
  shift || true
  case "${cmd}" in
    title) (($# == 1)) || die "usage: title <commit>"; cmd_title "$@" ;;
    bump) (($# == 1)) || die "usage: bump <title>"; cmd_bump "$@" ;;
    latest) cmd_latest ;;
    next) (($# == 2)) || die "usage: next <tag> <kind>"; cmd_next "$@" ;;
    pending) (($# == 2)) || die "usage: pending <tag> <commit>"; cmd_pending "$@" ;;
    has-notes) (($# == 1)) || die "usage: has-notes <patch>"; cmd_has_notes "$@" ;;
    notes) (($# == 2 || $# == 4)) || die "usage: notes <old> <new> [<kind> <title>]"; cmd_notes "$@" ;;
    fold) (($# == 2)) || die "usage: fold <version> <notes-file>"; cmd_fold "$@" ;;
    section) (($# == 1)) || die "usage: section <version>"; cmd_section "$@" ;;
    *) die "usage: release.sh title|bump|latest|next|pending|has-notes|notes|fold|section ..." ;;
  esac
}

main "$@"

#!/usr/bin/env bash
# Installs the collections pinned in ansible/requirements.yml into
# ansible/collections. Galaxy first; when Galaxy fails, each collection comes
# from its GitHub repository at the commit of its release tag (FALLBACK).
# Every run checks that FALLBACK carries the pinned versions and the commits
# their release tags point to, and that the installed versions equal the pins.
#
# Bumping a pin in requirements.yml means bumping its line in FALLBACK too.
set -euo pipefail

readonly REQUIREMENTS="ansible/requirements.yml"
readonly COLLECTIONS_DIR="ansible/collections"

# name version commit-of-the-release-tag
readonly FALLBACK="\
community.general 12.2.0 8919a545d303cd5def92f85b3cc4829f422e446b
ansible.posix 2.1.0 e54b8bf68f583f2324861a8cb113d4f1bb20f3de
kubernetes.core 6.4.0 90bc4c4b3b34c96a9df5e2c2d32a061c592eee4f
community.crypto 3.1.0 c9c3a41291dbb87aa4870003aef9e2572f33d76f"

# Prints "name version" for every collection requirements.yml pins.
pinned_collections() {
  python3 -c '
import sys, yaml
for c in yaml.safe_load(open(sys.argv[1]))["collections"]:
    print(c["name"], c["version"])
' "$REQUIREMENTS"
}

# Prints the fallback "version commit" of a collection, or fails.
fallback_of() {
  awk -v name="$1" '$1 == name { print $2, $3; found = 1 } END { exit !found }' \
    <<<"$FALLBACK"
}

# Fails when a pin has no FALLBACK line of the same version.
check_fallback_table() {
  local name version fb_version commit status=0
  while read -r name version; do
    if ! read -r fb_version commit < <(fallback_of "$name"); then
      echo "::error::$name $version has no fallback line in $0" >&2
      status=1
    elif [[ "$fb_version" != "$version" ]]; then
      echo "::error::$name: requirements.yml pins $version, the fallback in $0 is $fb_version" >&2
      status=1
    fi
  done <<<"$PINS"
  return "$status"
}

# Prints the commit refs/tags/<version> points to (the peeled line of an
# annotated tag comes last), or nothing when the tag does not exist. Retries
# twice; fails when GitHub cannot be reached.
tag_commit() {
  local repo="$1" version="$2" attempt out
  for attempt in 1 2 3; do
    if out="$(git ls-remote --tags "$repo" "refs/tags/${version}" "refs/tags/${version}^{}")"; then
      awk '{ sha = $1 } END { print sha }' <<<"$out"
      return 0
    fi
    if ((attempt < 3)); then sleep $((attempt * 5)); fi
  done
  return 1
}

# Fails when a FALLBACK commit is not the commit its release tag points to
# (annotated tags are peeled), so a mistyped commit fails on every run, not at
# the next Galaxy outage.
check_tag_commits() {
  local name version commit tagged status=0
  while read -r name version commit; do
    if ! tagged="$(tag_commit "https://github.com/ansible-collections/${name}.git" "$version")"; then
      echo "::error::$name: could not reach GitHub to check tag $version" >&2
      status=1
    elif [[ "$tagged" != "$commit" ]]; then
      echo "::error::$name: tag $version points to ${tagged:-nothing}, the fallback in $0 is $commit" >&2
      status=1
    fi
  done <<<"$FALLBACK"
  return "$status"
}

install_from_galaxy() {
  ansible-galaxy collection install --timeout 30 --no-deps \
    -r "$REQUIREMENTS" -p "$COLLECTIONS_DIR"
}

install_from_github() {
  local name version fb_version commit
  while read -r name version; do
    read -r fb_version commit < <(fallback_of "$name")
    ansible-galaxy collection install --force --no-deps -p "$COLLECTIONS_DIR" \
      "git+https://github.com/ansible-collections/${name}.git,${commit}"
  done <<<"$PINS"
}

# Prints the version installed in COLLECTIONS_DIR, or "none".
installed_version() {
  local manifest="$COLLECTIONS_DIR/ansible_collections/${1/.//}/MANIFEST.json"
  if [[ -f "$manifest" ]]; then
    python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["collection_info"]["version"])' \
      "$manifest"
  else
    echo none
  fi
}

# Fails when an installed version differs from the pinned one.
check_installed() {
  local name version found status=0
  while read -r name version; do
    found="$(installed_version "$name")"
    if [[ "$found" != "$version" ]]; then
      echo "::error::$name: requirements.yml pins $version, installed $found" >&2
      status=1
    fi
  done <<<"$PINS"
  return "$status"
}

main() {
  PINS="$(pinned_collections)"
  readonly PINS
  check_fallback_table
  check_tag_commits
  if ! install_from_galaxy; then
    echo "::warning::Ansible Galaxy failed; installing the pinned collections from GitHub"
    install_from_github
  fi
  check_installed
}

main "$@"

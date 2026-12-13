#!/usr/bin/env sh
# Soft Stop-hook nudge: warns to stderr when the session ends with lintable
# changes that never went through /post-impl-check. Always exits 0.

# Drain stdin so the hook protocol stays happy even though we ignore the event.
cat >/dev/null 2>&1 || true

# Locate the git repo for the current working directory.
GIT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
[ -z "$GIT_ROOT" ] && exit 0

# Per-worktree: .git/ in a main checkout, .git/worktrees/<name>/ in a linked one.
MARKER="$(git rev-parse --absolute-git-dir)/.claude-post-impl-ok"

# Collect modified or untracked lintable files (relative to repo root).
CHANGED="$(cd "$GIT_ROOT" && git status --porcelain 2>/dev/null \
    | awk '{ $1=""; sub(/^ /,""); print }' \
    | grep -E '\.(py|sh|tf|yml|yaml)$' || true)"

[ -z "$CHANGED" ] && exit 0

# If the marker is missing OR older than any modified lintable file, warn.
NEEDS_WARN=1
if [ -f "$MARKER" ]; then
    NEEDS_WARN=0
    while IFS= read -r f; do
        [ -z "$f" ] && continue
        if [ "$GIT_ROOT/$f" -nt "$MARKER" ]; then
            NEEDS_WARN=1
            break
        fi
    done <<EOF
$CHANGED
EOF
fi

if [ "$NEEDS_WARN" = "1" ]; then
    printf '⚠️  Session ending with unrun /post-impl-check on modified lintable files.\n' >&2
fi

exit 0

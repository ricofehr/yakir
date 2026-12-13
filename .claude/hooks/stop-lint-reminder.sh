#!/usr/bin/env sh
# Soft Stop-hook nudge: tells the user when the session ends with lintable
# changes that never went through /post-impl-check. Always exits 0; the
# message goes to stdout as JSON because stderr of a passing hook is not shown.

# Drain stdin so the hook protocol stays happy even though the event is ignored.
cat >/dev/null 2>&1 || true

GIT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
[ -z "$GIT_ROOT" ] && exit 0

# Per checkout: .git/ in a main checkout, the worktree's own git dir in a linked one.
MARKER="$(git rev-parse --absolute-git-dir)/.claude-post-impl-ok"

# Path column of each entry; for a rename ("old -> new") keep the new path.
# Lintable here: shell, Terraform, YAML, everything Ansible (group_vars have no
# extension) except the vendored collections, and the extensionless scripts.
CHANGED="$(cd "$GIT_ROOT" && git status --porcelain -uall 2>/dev/null |
  sed -e 's/^...//' -e 's/^.* -> //' |
  grep -E '\.(sh|tf|yml|yaml)$|^ansible/|^(up|deploy-to-libvirt|deploy-to-baremetal|\.claude/scripts/base-ref)$' |
  grep -v '^ansible/collections/' || true)"

[ -z "$CHANGED" ] && exit 0

NEEDS_WARN=1
if [ -f "$MARKER" ]; then
  NEEDS_WARN=0
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    if [ "$GIT_ROOT/$f" -nt "$MARKER" ]; then
      NEEDS_WARN=1
      break
    fi
  done <<EOF2
$CHANGED
EOF2
fi

if [ "$NEEDS_WARN" = "1" ]; then
  printf '{"systemMessage":"Modified lintable files did not go through /post-impl-check."}\n'
fi

exit 0

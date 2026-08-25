#!/usr/bin/env bash
# WorktreeCreate hook: create Claude Code worktrees in a sibling
# "<repo>-worktrees/<name>" directory instead of .claude/worktrees/.
# Receives hook JSON on stdin; must create the worktree itself and
# print its path on stdout (non-zero exit aborts creation).
set -euo pipefail

input=$(cat)

cwd=$(jq -r '.cwd // empty' <<<"$input")
[ -n "$cwd" ] && cd "$cwd"

# Docs show two input shapes: {name} (worktrees.md) and {worktree_path, branch} (hooks.md).
name=$(jq -r '.name // empty' <<<"$input")
if [ -z "$name" ]; then
    wtpath=$(jq -r '.worktree_path // empty' <<<"$input")
    name="${wtpath##*/}"
fi
if [ -z "$name" ]; then
    echo "WorktreeCreate hook: no worktree name in hook input" >&2
    exit 1
fi

# The worktree name is the branch name (task-NNN/<slug>); an explicit
# branch in the hook input wins over it. The folder flattens the
# branch's slashes (task-NNN/<slug> -> task-NNN-<slug>) so dirs are
# identifiable at a glance and stay one level deep.
branch=$(jq -r '.branch // empty' <<<"$input")
[ -n "$branch" ] || branch="$name"
worktree_name="${branch//\//-}"

repo_root=$(git rev-parse --show-toplevel)
dir="$(dirname "$repo_root")/$(basename "$repo_root")-worktrees/$worktree_name"
mkdir -p "$(dirname "$dir")"

if git show-ref --verify --quiet "refs/heads/$branch"; then
    git worktree add "$dir" "$branch" >&2
else
    git worktree add -b "$branch" "$dir" >&2
fi

# A worktree starts without submodules, and the compose wrapper is a link
# into one (stack/compose -> context/compose): initialise it here so the
# stack recipes work in the worktree. Non-fatal — Rust work needs no stack.
git -C "$dir" submodule update --init -- stack/context >&2 ||
    echo "WorktreeCreate hook: stack/context not initialised — run git submodule update --init in $dir" >&2

echo "$dir"
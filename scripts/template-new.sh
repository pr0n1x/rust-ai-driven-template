#!/usr/bin/env bash
# Creates a new project from this template, with no agent involved:
#
#     scripts/template-new.sh ../my-service my-service
#
# The target gets the template's committed files (links and file modes
# kept), a fresh git repository on `develop`, the stacx submodule at the commit the template pins, and the project name in
# place of the placeholder. Nothing is committed: the first commit is
# yours. What is left needs judgement — the TEMPLATE markers — and is the
# `template-init` skill's job, in an agent session inside the new project.
set -euo pipefail

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <target-directory> <project-name>" >&2
    exit 1
fi
target="$1"
name="$2"
if [[ ! "$name" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]]; then
    echo "not a usable name: '$name' — lowercase letters, digits and single hyphens, starting with a letter" >&2
    exit 1
fi
if [ -e "$target" ] && [ -n "$(ls -A "$target")" ]; then
    echo "$target exists and is not empty" >&2
    exit 1
fi

template=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
submodule_path="stack/context"
submodule_url=$(git -C "$template" config -f .gitmodules "submodule.$submodule_path.url")
submodule_commit=$(git -C "$template" rev-parse "HEAD:$submodule_path")

mkdir -p "$target"
target=$(cd "$target" && pwd)
# The committed tree, not the working directory: an archive keeps symlinks
# and executable bits, and leaves the submodule as an empty directory.
git -C "$template" archive HEAD | tar -x -C "$target"

cd "$target"
git init -q -b develop
rmdir "$submodule_path"
git submodule add -q "$submodule_url" "$submodule_path"
git -C "$submodule_path" checkout -q "$submodule_commit"

rm scripts/template-new.sh
scripts/template-rename.sh "$name"

git add -A
echo
echo "Created $target. Next, inside it:"
echo "  1. start an agent and ask it to initialise the project (the template-init skill)"
echo "  2. review, then make the first commit and create \`main\` from it"

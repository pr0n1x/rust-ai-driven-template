#!/usr/bin/env bash
# Creates a new project from this template, with no agent involved:
#
#     scripts/template-new.sh ../my-service my-service
#     scripts/template-new.sh --force ../existing-folder my-service
#
# The target gets the template's committed files (links and file modes
# kept), a fresh git repository on `develop`, the stacx submodule at the
# commit the template pins, and the project name in place of the
# placeholder. Nothing is committed: the first commit is yours. What is
# left needs judgement — the TEMPLATE markers — and is the `template-init`
# skill's job, in an agent session inside the new project.
#
# A target that already holds files is refused unless --force is given.
# With it, a file that exists in the target is never overwritten: it is
# skipped and listed in the report at the end. An existing git repository
# is kept as it is, and nothing is staged in it.
set -euo pipefail

usage() {
    echo "Usage: $0 [--force] <target-directory> <project-name>" >&2
    exit 1
}

force=""
if [ "${1:-}" = "--force" ] || [ "${1:-}" = "-f" ]; then
    force=1
    shift
fi
[ "$#" -eq 2 ] || usage
target="$1"
name="$2"
if [[ ! "$name" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]]; then
    echo "not a usable name: '$name' — lowercase letters, digits and single hyphens, starting with a letter" >&2
    exit 1
fi
if [ -e "$target" ] && [ -n "$(ls -A "$target")" ] && [ -z "$force" ]; then
    echo "$target exists and is not empty — pass --force to copy around what is there" >&2
    exit 1
fi

template=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
submodule_path="stack/context"
submodule_url=$(git -C "$template" config -f .gitmodules "submodule.$submodule_path.url")
submodule_commit=$(git -C "$template" rev-parse "HEAD:$submodule_path")

mkdir -p "$target"
target=$(cd "$target" && pwd)

# What is already there, checked before anything is written. A link counts
# as existing even when its target does not.
skipped=()
copied=$(mktemp)
trap 'rm -f "$copied"' EXIT
while IFS= read -r -d '' file; do
    # The submodule entry is no file to copy; it is handled further down.
    [ "$file" != "$submodule_path" ] || continue
    if [ -e "$target/$file" ] || [ -L "$target/$file" ]; then
        skipped+=("$file")
    else
        printf '%s\0' "$file" >>"$copied"
    fi
done < <(git -C "$template" ls-files -z)

was_skipped() {
    local file
    for file in "${skipped[@]}"; do
        [ "$file" = "$1" ] && return 0
    done
    return 1
}

# The committed tree, not the working directory: an archive keeps symlinks
# and executable bits, and leaves the submodule as an empty directory.
# --skip-old-files is what keeps every existing file as it is.
git -C "$template" archive HEAD | tar -x --skip-old-files -C "$target"

cd "$target"
new_repository=""
if ! git rev-parse --show-toplevel >/dev/null 2>&1 || [ "$(git rev-parse --show-toplevel)" != "$target" ]; then
    git init -q -b develop
    new_repository=1
fi

# The submodule is added only into a directory that is empty or absent;
# one that already holds something is the target's own and is reported.
if [ -n "$(git ls-files -s "$submodule_path" | grep '^160000' || true)" ]; then
    :
elif [ -d "$submodule_path" ] && [ -n "$(ls -A "$submodule_path")" ]; then
    skipped+=("$submodule_path/ (not empty — the stacx submodule was not added)")
else
    [ ! -d "$submodule_path" ] || rmdir "$submodule_path"
    git submodule add -q "$submodule_url" "$submodule_path"
    git -C "$submodule_path" checkout -q "$submodule_commit"
fi

# The template's own scripts go only if they are the template's: a file of
# the same name that was already in the target is not touched.
was_skipped scripts/template-new.sh || rm scripts/template-new.sh
if was_skipped scripts/template-rename.sh; then
    echo "scripts/template-rename.sh was already in the target — the placeholder was not replaced" >&2
else
    # Only what was just copied is renamed: nothing that was already in
    # the target is rewritten.
    TEMPLATE_RENAME_FILES="$copied" scripts/template-rename.sh "$name"
fi

[ -z "$new_repository" ] || git add -A

echo
echo "Created the project in $target."
if [ "${#skipped[@]}" -gt 0 ]; then
    echo
    echo "Skipped, already in the target (${#skipped[@]}):"
    printf '  %s\n' "${skipped[@]}"
    echo "Compare each with the template's version and merge by hand what the project needs."
fi
if [ -z "$new_repository" ]; then
    echo
    echo "The target was already a git repository: nothing was staged."
fi
echo
echo "Next, inside it:"
echo "  1. start an agent and ask it to initialise the project (the template-init skill)"
echo "  2. review, then make the first commit and create \`main\` from it"

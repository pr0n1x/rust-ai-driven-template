#!/usr/bin/env bash
# Gives the template its project name: replaces the placeholder `projname`
# in every file git tracks or would track, in the two spellings it occurs
# in, and then removes itself. It needs a git repository, but not a commit
# or a staged file: a tree copied by hand and `git init`-ed is enough.
#
# TEMPLATE_RENAME_FILES may name a file holding a NUL-separated list of
# paths; only those are then rewritten. template-new.sh uses it so that a
# file which was already in the target is never touched.
#
#     scripts/template-rename.sh my-service
#
#   projname   -> my-service    crate and image names, the compose project,
#                              the `.test` zone, prose
#   projname_  -> my_service_   Rust identifiers
#
# The name must work as a DNS label, a crate name prefix and a compose
# project name at once, hence the narrow shape it is checked against.
set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <project-name>" >&2
    exit 1
fi
name="$1"
if [[ ! "$name" =~ ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ ]]; then
    echo "not a usable name: '$name' — lowercase letters, digits and single hyphens, starting with a letter" >&2
    exit 1
fi
snake="${name//-/_}"

root=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel 2>/dev/null) || {
    echo "not inside a git repository — run \`git init\` in the project root first" >&2
    exit 1
}
cd "$root"
self="scripts/template-rename.sh"

changed=0
while IFS= read -r -d '' file; do
    # Regular files only: the submodule entry and the skill links are not
    # this script's to rewrite.
    [ -f "$file" ] && [ ! -L "$file" ] || continue
    [ "$file" != "$self" ] || continue
    grep -qI projname "$file" || continue
    sed -i -e "s/projname_/${snake}_/g" -e "s/projname/${name}/g" "$file"
    changed=$((changed + 1))
done < <(if [ -n "${TEMPLATE_RENAME_FILES:-}" ]; then cat -- "$TEMPLATE_RENAME_FILES"; else git ls-files -z --cached --others --exclude-standard; fi)

if [ "$changed" -eq 0 ]; then
    echo "no file contains the placeholder — nothing renamed; is this tree already named?" >&2
    exit 1
fi

rm -- "$self"
echo "Renamed the project to '$name' in $changed file(s); removed $self."
echo "Next: resolve the TEMPLATE markers (grep -rn TEMPLATE --exclude-dir=stack/context), then \`just p\`."

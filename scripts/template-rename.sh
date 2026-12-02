#!/usr/bin/env bash
# Gives the template its project name: replaces the placeholder `projname`
# in every tracked file, in the two spellings it occurs in, and then
# removes itself.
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

cd "$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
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
done < <(git ls-files -z)

rm -- "$self"
echo "Renamed the project to '$name' in $changed file(s); removed $self."
echo "Next: resolve the TEMPLATE markers (grep -rn TEMPLATE --exclude-dir=stack/context), then \`just p\`."

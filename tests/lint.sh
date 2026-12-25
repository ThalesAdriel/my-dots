#!/bin/bash
# Static checks. Runs them all and only then fails, so one run shows every problem.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
failed=0

check() {
    local name=$1 out
    shift
    if out=$("$@" 2>&1); then
        echo "ok    $name"
    else
        printf 'FAIL  %s\n%s\n' "$name" "$out"
        failed=1
    fi
}

shell_files() {
    git ls-files -z | xargs -0 awk 'FNR == 1 { if (/^#!.*(\/| )(ba)?sh$/) print FILENAME; nextfile }'
}

# The fuzzel menus keep their entries after this marker, past the code.
code_of() {
    sed '/^### DATA ###$/,$d' "$1"
}

# On purpose in these scripts: package lists split into words (SC2046, SC2086, SC2206), an empty
# CDPATH= (SC1007), ls on /sys links (SC2010), exec on the first match of a loop (SC2093).
SHELLCHECK_SKIP=SC1007,SC1091,SC2010,SC2046,SC2086,SC2093,SC2206

shell_lint() {
    local file dialect status=0
    while IFS= read -r file; do
        case "$(head -n 1 "$file")" in
        *bash) dialect="bash" ;;
        *) dialect="sh" ;;
        esac
        code_of "$file" | "$dialect" -n || { echo "syntax: $file"; status=1; }
        code_of "$file" | shellcheck -s "$dialect" -S warning -e "$SHELLCHECK_SKIP" - || { echo "shellcheck: $file"; status=1; }
    done < <(shell_files)
    return "$status"
}

lua_syntax() {
    git ls-files -z '*.lua' | xargs -0 -n 1 luac -p
}

json_syntax() {
    git ls-files -z '*.json' | xargs -0 -n 1 python3 -m json.tool --no-ensure-ascii >/dev/null
}

toml_syntax() {
    python3 -c 'import sys, tomllib; [tomllib.load(open(f, "rb")) for f in sys.argv[1:]]' $(git ls-files '*.toml')
}

python_syntax() {
    python3 -c 'import ast, sys; [ast.parse(open(f).read(), f) for f in sys.argv[1:]]' $(git ls-files '*.py')
}

fish_syntax() {
    fish --no-execute fish/config.fish
}

# The dotfiles go to other machines, so nothing may point to my home folder.
personal_paths() {
    ! git grep -nIE '/home/[a-z]' -- . ':!tests' ':!.github' | grep -v '/home/user/'
}

readme_images() {
    local image status=0
    while IFS= read -r image; do
        [ -f "$image" ] || { echo "README.md points to a missing file: $image"; status=1; }
    done < <(grep -oE 'screenshots/[A-Za-z0-9_.-]+' README.md | sort -u)
    return "$status"
}

check "shell scripts" shell_lint
check "lua" lua_syntax
check "json" json_syntax
check "toml" toml_syntax
check "python" python_syntax
check "fish" fish_syntax
check "no personal paths" personal_paths
check "README images" readme_images
check "workflows" actionlint
exit "$failed"

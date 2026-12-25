#!/bin/bash
# Installs an older version, customizes it, and updates to this one. Same rule as e2e.sh: only in a container.
# usage: upgrade.sh [old commit or tag]
set -euo pipefail
[ "${CI:-}" = true ] || { echo "this changes /etc/greetd; run it in a throwaway container with CI=true"; exit 1; }

repo=$(cd "$(dirname "$0")/.." && pwd)
config="$HOME/.config"
export XDG_CONFIG_HOME="$config"
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR
work=$(mktemp -d)

# The last release. Until there is one, what main had before the installer was fixed in December 2026.
old=${1:-$(git -C "$repo" describe --tags --abbrev=0 HEAD^ 2>/dev/null || git -C "$repo" rev-list -1 --before=2026-12-20 HEAD)}
[ -n "$old" ] || { echo "FAIL  no older version, is this a shallow clone?"; exit 1; }
echo "== from $(git -C "$repo" log -1 --format='%h %s' "$old")"

fail() {
    echo "FAIL  $1"
    [ -z "${2:-}" ] || echo "$2"
    exit 1
}

config_ok() {
    local out
    out=$(Hyprland --verify-config --config "$config/hypr/hyprland.lua" 2>&1) || true
    [ "$(tail -n 1 <<<"$out")" = "config ok" ] || fail "Hyprland accepts the config $1" "$out"
    echo "ok    Hyprland accepts the config $1"
}

list() {
    sed -n "/^$1=\"\$/,/^\"\$/p" "$repo/install.sh" | sed '1d;$d'
}

sums() {
    (cd "$config" && find . -type f -print0 | sort -z | xargs -0 sha256sum)
}

mkdir "$work/old"
git -C "$repo" archive "$old" | tar -x -C "$work/old"
yes 2>/dev/null | "$work/old/install.sh" --config >"$work/old.log" || [ -f "$config/hypr/hyprland.lua" ] || fail "the old version installs" "$(cat "$work/old.log")"
config_ok "of the old version"

# A change of mine in every file --update promises to keep, still valid for Hyprland.
mapfile -t kept < <(list LOCAL_CONFIGS; list ROOT_CONFIGS)
[ "${#kept[@]}" -gt 5 ] || fail "LOCAL_CONFIGS was not found in install.sh"
for file in "${kept[@]}"; do
    [ -f "$config/$file" ] || continue
    case "$file" in
        *.lua) echo "-- mine" ;;
        *.json) echo ;;
        *) echo "# mine" ;;
    esac >>"$config/$file"
done
mkdir -p "$config/fish/functions" "$config/mpv/scripts" "$config/unrelated"
for file in fish/functions/mine.fish mpv/scripts/mine.lua unrelated/file; do
    echo mine >"$config/$file"
    kept+=("$file")
done
for file in "${kept[@]}"; do
    [ ! -f "$config/$file" ] || (cd "$config" && sha256sum "$file")
done >"$work/kept"
# Left behind by a version even older than that one.
for dir in $(list OWNED_DIRS); do
    echo old >"$config/$dir/Old.qml"
done
sums >"$work/before"

echo "== --update"
"$repo/install.sh" --update >"$work/new.log" 2>&1 || fail "--update runs" "$(cat "$work/new.log")"
(cd "$config" && sha256sum --quiet -c "$work/kept") || fail "my files were kept"
echo "ok    $(wc -l <"$work/kept") files of mine kept"

# Everything else has to be what a clean clone has.
shipped=0
while IFS= read -r file; do
    case "$file" in
        tests/* | screenshots/* | .github/* | */.gitignore | */README* | */LICENSE*) continue ;;
        */*) ;;
        *) continue ;;
    esac
    grep -q "  $file\$" "$work/kept" && continue
    cmp "$repo/$file" "$config/$file" || fail "$file is the new one"
    shipped=$((shipped + 1))
done < <(git -C "$repo" ls-files)
[ "$shipped" -gt 100 ] || fail "only $shipped files were compared"
echo "ok    $shipped files are the new ones"

for dir in $(list OWNED_DIRS); do
    extra=$(comm -13 <(git -C "$repo" ls-files "$dir" | sort) <(cd "$config" && find "$dir" -type f | sort))
    [ -z "$extra" ] || fail "nothing old is left in $dir" "$extra"
    echo "ok    nothing old is left in $dir"
done
config_ok "after the update"

echo "== --restore"
echo 1 | "$repo/install.sh" --restore >"$work/restore.log" 2>&1 || fail "--restore runs" "$(cat "$work/restore.log")"
(cd "$config" && sha256sum --quiet -c "$work/before") || fail "the old version is back"
echo "ok    every file of the old version is back"
config_ok "after the restore"

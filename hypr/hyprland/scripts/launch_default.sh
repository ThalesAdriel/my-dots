#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
    exit 1
fi

role="$1"
shift

script_dir="$(cd "$(dirname "$0")" && pwd)"

query_mime_default() {
    local mime="$1"
    local id=""

    if command -v xdg-mime >/dev/null 2>&1; then
        id="$(xdg-mime query default "$mime" 2>/dev/null | head -n 1 | tr -d '\r' || true)"
    fi

    if [ -z "$id" ] && command -v gio >/dev/null 2>&1; then
        id="$(LC_ALL=C gio mime "$mime" 2>/dev/null | sed -n '1s/^Default application for .*: //p' | head -n 1 | tr -d '\r' || true)"
    fi

    printf '%s\n' "$id"
}

find_desktop_file() {
    local id="$1"
    local rel="${id//-//}"
    local dir
    local -a dirs=()

    dirs+=("${XDG_DATA_HOME:-$HOME/.local/share}")
    IFS=: read -r -a xdg_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    dirs+=("${xdg_dirs[@]}")
    dirs+=("$HOME/.local/share/flatpak/exports/share" "/var/lib/flatpak/exports/share")

    for dir in "${dirs[@]}"; do
        [ -n "$dir" ] || continue
        if [ -f "$dir/applications/$id" ]; then
            printf '%s\n' "$dir/applications/$id"
            return 0
        fi
        if [ "$rel" != "$id" ] && [ -f "$dir/applications/$rel" ]; then
            printf '%s\n' "$dir/applications/$rel"
            return 0
        fi
    done
    return 1
}

launch_desktop() {
    local id="$1"
    local desktop_file=""

    desktop_file="$(find_desktop_file "$id" || true)"
    [ -n "$desktop_file" ] || return 1

    if command -v gtk-launch >/dev/null 2>&1; then
        exec gtk-launch "$id"
    fi

    if command -v gio >/dev/null 2>&1; then
        exec gio launch "$desktop_file"
    fi

    local exec_line
    exec_line="$(awk '
        /^\[/ { in_entry = ($0 == "[Desktop Entry]"); next }
        in_entry && /^Exec=/ { print substr($0, 6); exit }
    ' "$desktop_file")"

    if [ -n "$exec_line" ]; then
        # Strip freedesktop Exec field codes (%u, %U, %f, %F, %i, %c, %k, etc.)
        exec_line="$(printf '%s' "$exec_line" | sed -E 's/%[fFuUdDnNickvm]//g; s/%%/%/g')"
        # shellcheck disable=SC2086
        exec $exec_line
    fi

    return 1
}

desktop_id=""

case "$role" in
    browser)
        desktop_id="$(query_mime_default "x-scheme-handler/https")"
        if [ -z "$desktop_id" ] && command -v xdg-settings >/dev/null 2>&1; then
            desktop_id="$(xdg-settings get default-web-browser 2>/dev/null | head -n 1 | tr -d '\r' || true)"
        fi
        if [ -z "$desktop_id" ]; then
            desktop_id="$(query_mime_default "x-scheme-handler/http")"
        fi
        if [ -z "$desktop_id" ]; then
            desktop_id="$(query_mime_default "text/html")"
        fi
        ;;
    filemanager|files)
        desktop_id="$(query_mime_default "inode/directory")"
        ;;
    terminal)
        if command -v xdg-terminal-exec >/dev/null 2>&1; then
            exec xdg-terminal-exec
        fi
        ;;
esac

if [ -n "$desktop_id" ]; then
    launch_desktop "$desktop_id" || true
fi

if [ $# -gt 0 ] && [ -x "$script_dir/launch_first_available.sh" ]; then
    exec "$script_dir/launch_first_available.sh" "$@"
fi

exit 1

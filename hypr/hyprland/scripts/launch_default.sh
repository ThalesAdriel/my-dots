#!/usr/bin/env bash
set -euo pipefail

focus_existing=0
if [ "${1:-}" = "--focus" ]; then
    focus_existing=1
    shift
fi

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

try_focus_existing() {
    local id="$1"
    local desktop_file="$2"
    shift 2

    command -v hyprctl >/dev/null 2>&1 || return 1
    command -v python3 >/dev/null 2>&1 || return 1

    local clients_json
    clients_json="$(hyprctl -j clients 2>/dev/null || true)"
    [ -n "$clients_json" ] || return 1

    local match
    match="$(python3 -c '
import json, os, re, shlex, sys

id_val = sys.argv[1]
desktop_file = sys.argv[2]
fallbacks = sys.argv[3:]
raw = sys.stdin.read().strip()
if not raw:
    sys.exit(0)
try:
    clients = json.loads(raw)
except Exception:
    sys.exit(0)

cands = set()
def add(name):
    name = (name or "").strip().lower()
    if name:
        cands.add(name)

if id_val:
    stem = id_val[:-8] if id_val.endswith(".desktop") else id_val
    add(stem)
    if "." in stem:
        add(stem.rsplit(".", 1)[-1])

if desktop_file and os.path.isfile(desktop_file):
    in_entry = False
    try:
        with open(desktop_file, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                s = line.strip()
                if s.startswith("["):
                    in_entry = (s == "[Desktop Entry]")
                    continue
                if not in_entry:
                    continue
                if s.startswith("StartupWMClass="):
                    add(s.split("=", 1)[1])
                elif s.startswith("Exec="):
                    exec_val = re.sub(r"%[fFuUdDnNickvm]", "", s.split("=", 1)[1]).strip()
                    try:
                        tokens = shlex.split(exec_val)
                    except Exception:
                        tokens = exec_val.split()
                    if tokens:
                        i = 0
                        while i < len(tokens) and (tokens[i] == "env" or "=" in tokens[i]):
                            i += 1
                        if i < len(tokens):
                            exe = os.path.basename(tokens[i])
                            if exe == "flatpak" and i + 2 < len(tokens) and tokens[i + 1] == "run":
                                app_id = tokens[i + 2]
                                add(app_id)
                                if "." in app_id:
                                    add(app_id.rsplit(".", 1)[-1])
                            else:
                                add(exe)
    except OSError:
        pass

if not cands:
    for fb in fallbacks:
        tok = fb.strip().split()
        if tok:
            add(os.path.basename(tok[0]))

for c in clients:
    if not isinstance(c, dict):
        continue
    if c.get("mapped") is False:
        continue
    cls = (c.get("class") or "").strip().lower()
    icls = (c.get("initialClass") or "").strip().lower()
    if cls in cands or icls in cands:
        addr = str(c.get("address") or "").strip()
        ws = c.get("workspace") or {}
        ws_id = ws.get("id") if isinstance(ws, dict) else ""
        if addr:
            print(f"{addr}\t{ws_id}")
            break
' "$id" "$desktop_file" "$@" <<< "$clients_json" || true)"

    [ -n "$match" ] || return 1

    local addr="${match%%$'\t'*}"
    local ws_id="${match#*$'\t'}"
    [ -n "$addr" ] || return 1

    # Prefer Hyprland Lua dispatcher (switches workspace and focuses window atomically); fall back to classic Hyprland.
    local res
    res="$(hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" 2>/dev/null || true)"
    if printf '%s\n' "$res" | grep -qi '^ok$'; then
        return 0
    fi

    if [ -n "$ws_id" ] && [ "$ws_id" -gt 0 ] 2>/dev/null; then
        hyprctl dispatch workspace "$ws_id" >/dev/null 2>&1 || true
    fi
    hyprctl dispatch focuswindow "address:$addr" >/dev/null 2>&1 && return 0

    return 1
}

launch_desktop() {
    local id="$1"
    local desktop_file="$2"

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
        if [ "$focus_existing" -eq 0 ] && command -v xdg-terminal-exec >/dev/null 2>&1; then
            exec xdg-terminal-exec
        fi
        ;;
esac

desktop_file=""
if [ -n "$desktop_id" ]; then
    desktop_file="$(find_desktop_file "$desktop_id" || true)"
fi

if [ "$focus_existing" -eq 1 ]; then
    if try_focus_existing "$desktop_id" "$desktop_file" "$@"; then
        exit 0
    fi
fi

if [ -n "$desktop_id" ] && [ -n "$desktop_file" ]; then
    launch_desktop "$desktop_id" "$desktop_file" || true
fi

if [ $# -gt 0 ] && [ -x "$script_dir/launch_first_available.sh" ]; then
    exec "$script_dir/launch_first_available.sh" "$@"
fi

exit 1

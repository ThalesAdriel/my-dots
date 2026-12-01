#!/bin/sh
# Measures where qsbar spends: its own CPU, the CPU and number of the processes
# it spawns, and what each external command it uses costs.
#
#   tools/profile.sh            20 s idle
#   tools/profile.sh 30         30 s idle
#   tools/profile.sh 20 --ui    also with the overview and the settings window open
#   tools/profile.sh --static   run static QML RAM/perf audit (no live session needed)
#
# Runs on the host, inside the Hyprland session, with the bar already up. It
# changes nothing; --ui opens and closes the overview and the settings window.

STATIC_ONLY=0
SECS=20
UI=
for arg in "$@"; do
    case "$arg" in
    --static) STATIC_ONLY=1 ;;
    --ui) UI=--ui ;;
    [0-9]*) SECS=$arg ;;
    esac
done

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
QSBAR_DIR=$(dirname -- "$SCRIPT_DIR")
SHELL_QML=${QSBAR_SHELL:-$HOME/.config/qsbar/shell.qml}
WALLPAPERS=${QSBAR_WALLPAPERS:-$HOME/Pictures/wallpapers}
TICK=$(getconf CLK_TCK 2>/dev/null || echo 100)
PAGESIZE_KB=$(($(getconf PAGESIZE 2>/dev/null || echo 4096) / 1024))
LOG=$(mktemp)
trap 'rm -f "$LOG"' EXIT

now_ms() { echo $(($(date +%s%N) / 1000000)); }

# Detailed RAM breakdown from /proc/$PID/smaps_rollup + /proc/$PID/status (in MB).
read_mem() {
    MEM_PSS="?" MEM_PRIV="?" MEM_ANON="?" MEM_FILE="?" MEM_SHMEM="?" MEM_HWM="?"
    if [ -r "/proc/$PID/smaps_rollup" ]; then
        eval "$(awk '
            /^Pss:/           { printf "MEM_PSS=%d ", $2/1024 }
            /^Private_Dirty:/ { printf "MEM_PRIV=%d ", $2/1024 }
        ' "/proc/$PID/smaps_rollup" 2>/dev/null)"
    fi
    if [ -r "/proc/$PID/status" ]; then
        eval "$(awk '
            /^RssAnon:/  { printf "MEM_ANON=%d ", $2/1024 }
            /^RssFile:/  { printf "MEM_FILE=%d ", $2/1024 }
            /^RssShmem:/ { printf "MEM_SHMEM=%d ", $2/1024 }
            /^VmHWM:/    { printf "MEM_HWM=%d ", $2/1024 }
        ' "/proc/$PID/status" 2>/dev/null)"
    fi
}

static_audit() {
    echo
    echo "== static QML RAM/perf audit ($QSBAR_DIR)"
    if ! command -v python3 >/dev/null 2>&1; then
        echo "  (python3 not found; skipping static audit)"
        return
    fi
    python3 - "$QSBAR_DIR" <<'PYEOF'
import glob, os, re, sys

root = sys.argv[1]
files = sorted(glob.glob(os.path.join(root, "**", "*.qml"), recursive=True))

def find_blocks(text, type_name):
    out = []
    for m in re.finditer(r"(?<![A-Za-z0-9_])" + type_name + r"\s*\{", text):
        start = m.start()
        ln = text.count("\n", 0, start) + 1
        depth = 0
        i = m.end() - 1
        while i < len(text):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    out.append((ln, text[start:i + 1]))
                    break
            i += 1
    return out

issues = []
eager_heavy_windows = []
lazy_windows = 0
eager_windows = 0
wrapped_egl_windows = 0
unwrapped_egl_windows = []
repeating_timers = 0
image_count = 0

def is_window_wrapped(text, start_pos):
    # Check enclosing context before start_pos for Loader / LazyLoader / named Component loaded by Loader / gated Variants
    prefix = text[:start_pos]
    depth = 0
    enclosing = []
    i = len(prefix) - 1
    while i >= 0:
        c = prefix[i]
        if c == "}":
            depth += 1
        elif c == "{":
            if depth > 0:
                depth -= 1
            else:
                hdr = prefix[max(0, i - 160):i]
                body_head = prefix[i:min(len(prefix), i + 120)]
                enclosing.append((hdr, body_head))
        i -= 1
    for hdr, body_head in enclosing:
        if re.search(r"\b(LazyLoader|Loader)\s*$", hdr) or re.search(r"\bsourceComponent\s*:\s*Component\s*$", hdr):
            return True
        if re.search(r"\bComponent\s*$", hdr):
            id_m = re.search(r"\bid\s*:\s*(\w+)", body_head)
            if id_m and re.search(r"\bsourceComponent\s*:\s*" + re.escape(id_m.group(1)) + r"\b", text):
                return True
        if re.search(r"\bVariants\s*$", hdr) and re.search(r"model\s*:\s*[^\n]*\?[^\n]*\[\]", body_head):
            return True
    return False

for f in files:
    rel = os.path.relpath(f, root)
    txt = open(f, encoding="utf-8").read()
    for kind in ("PanelWindow", "PopupWindow"):
        for m in re.finditer(r"(?<![A-Za-z0-9_])" + kind + r"\s*\{", txt):
            start = m.start()
            ln = txt.count("\n", 0, start) + 1
            depth = 0
            i = m.end() - 1
            blk = ""
            while i < len(txt):
                if txt[i] == "{":
                    depth += 1
                elif txt[i] == "}":
                    depth -= 1
                    if depth == 0:
                        blk = txt[start:i + 1]
                        break
                i += 1
            wrapped = is_window_wrapped(txt, start)
            has_loader = wrapped or bool(re.search(r"\b(LazyLoader|Loader)\s*\{", blk))
            lines = blk.count("\n") + 1
            if wrapped:
                wrapped_egl_windows += 1
            else:
                unwrapped_egl_windows.append(f"{rel}:{ln} ({kind})")
            if has_loader:
                lazy_windows += 1
            else:
                eager_windows += 1
                if lines > 80 and rel not in ("components/BarPopup.qml", "modules/Plank.qml"):
                    eager_heavy_windows.append(f"  [Window] {rel}:{ln} eager {kind} ({lines} lines) without Loader")
                elif lines > 80 and rel == "modules/Plank.qml" and "id: pinPicker" in blk:
                    eager_heavy_windows.append(f"  [Window] {rel}:{ln} eager pinPicker {kind} ({lines} lines) without Loader")
    for ln, blk in find_blocks(txt, "Timer"):
        if re.search(r"\brepeat\s*:\s*true\b", blk):
            repeating_timers += 1
    for ln, blk in find_blocks(txt, "Image"):
        image_count += 1
        miss = []
        if "sourceSize" not in blk:
            miss.append("sourceSize")
        if "asynchronous" not in blk:
            miss.append("asynchronous")
        if not re.search(r"\bcache\s*:", blk):
            miss.append("cache")
        if miss:
            issues.append(f"  [Image] {rel}:{ln} missing {', '.join(miss)}")
    for ln, blk in find_blocks(txt, "ScreencopyView"):
        if re.search(r"\blive\s*:\s*true\b", blk):
            issues.append(f"  [ScreencopyView] {rel}:{ln} live: true (continuous GPU capture)")
    for i, line in enumerate(txt.splitlines(), 1):
        if re.search(r"\blayer\.enabled\s*:\s*true\b", line):
            issues.append(f"  [Layer] {rel}:{i} permanent layer.enabled: true (GPU FBO texture)")

all_issues = issues + eager_heavy_windows
print(f"  scanned {len(files)} QML files, {len(all_issues)} issue(s) found")
print(f"  EGL surfaces: {wrapped_egl_windows} wrapped (0 idle EGL RAM), {len(unwrapped_egl_windows)} top-level unwrapped")
print(f"  windows: {lazy_windows} lazy (Loader-backed), {eager_windows} eager ({len(eager_heavy_windows)} heavy un-lazied)")
print(f"  images: {image_count} checked (sourceSize + async + cache: false), repeating timers: {repeating_timers}")
for w in unwrapped_egl_windows:
    print(f"    [unwrapped EGL] {w}")
for item in all_issues:
    print(item)
PYEOF
}

# utime stime cutime cstime threads rss_pages, without a fork: the name in
# parentheses may have spaces, so everything up to the last ")" is cut off.
read_stat() {
    read -r line <"/proc/$PID/stat" || return 1
    set -- ${line##*) }
    UT=${12} ST=${13} CUT=${14} CST=${15} THREADS=${18} RSS=${22}
}

# /proc/PID/task/*/children where the kernel has it, pgrep -P where it does not.
children_of() {
    found=
    for f in /proc/"$PID"/task/*/children; do
        # No trailing newline, so read fails even though it read the line.
        kids=
        [ -r "$f" ] && { read -r kids <"$f" || true; }
        found="$found$kids"
    done
    [ -n "$found" ] && echo "$found" || pgrep -P "$PID" 2>/dev/null
}

# One phase: samples the children every 50 ms and compares /proc/PID/stat before and after.
phase() {
    label=$1
    secs=$2
    : >"$LOG"
    seen=" "
    read_stat || { echo "qsbar exited during the measurement"; exit 1; }
    ut0=$UT st0=$ST cut0=$CUT cst0=$CST rss0=$RSS
    read -r _ forks0 <<EOF
$(grep '^processes' /proc/stat)
EOF
    t0=$(now_ms)
    i=0
    while [ $i -lt $((secs * 20)) ]; do
        for kid in $(children_of); do
            case $seen in
            *" $kid "*) ;;
            *)
                seen="$seen$kid "
                # A script handed to sh -c spans several lines; here it becomes one.
                { tr '\0\n' '  ' <"/proc/$kid/cmdline" 2>/dev/null; echo; } >>"$LOG"
                ;;
            esac
        done
        sleep 0.05
        i=$((i + 1))
    done
    t1=$(now_ms)
    read_stat || { echo "qsbar exited during the measurement"; exit 1; }
    read_mem
    read -r _ forks1 <<EOF
$(grep '^processes' /proc/stat)
EOF
    elapsed=$((t1 - t0))
    own=$(((UT + ST - ut0 - st0) * 1000 / TICK))
    kids=$(((CUT + CST - cut0 - cst0) * 1000 / TICK))
    rss_mb=$((RSS * PAGESIZE_KB / 1024))
    rss_delta_kb=$(((RSS - rss0) * PAGESIZE_KB))

    echo
    echo "== $label ($((elapsed / 1000)) s)"
    echo "  qsbar CPU:           $own ms  ($(awk "BEGIN{printf \"%.2f\", $own*100/$elapsed}")% of one core)"
    echo "  children CPU:        $kids ms  ($(awk "BEGIN{printf \"%.2f\", $kids*100/$elapsed}")% of one core)"
    echo "  memory (RSS):        ${rss_mb} MB (delta ${rss_delta_kb} KB, peak ${MEM_HWM} MB), $THREADS threads"
    echo "  memory breakdown:    PSS ${MEM_PSS} MB | private ${MEM_PRIV} MB | anon ${MEM_ANON} MB | file ${MEM_FILE} MB | shmem ${MEM_SHMEM} MB"
    echo "  forks system-wide:   $((forks1 - forks0)) (includes this script's ~$((secs * 20)) sleeps)"
    echo "  children seen (sampled every 50 ms, very short ones can slip through):"
    tr '\0' ' ' <"$LOG" | awk '
        NF == 0 { next }
        {
            if (match($0, /qsbar-[a-z-]+/)) key = substr($0, RSTART, RLENGTH)
            else { key = $1; sub(/.*\//, "", key); if (NF > 1) key = key " " $2; if (NF > 2) key = key " " $3 }
            count[substr(key, 1, 48)]++
        }
        END { for (k in count) printf "    %4d  %s\n", count[k], k }' | sort -rn
    [ -s "$LOG" ] || echo "    none"
}

# Median of 5 runs, in ms.
bench() {
    name=$1
    needs=$2
    shift 2
    command -v "$needs" >/dev/null 2>&1 || { printf '  %-44s %s\n' "$name" "(no $needs)"; return; }
    for _ in 1 2 3 4 5; do
        a=$(date +%s%N)
        "$@" >/dev/null 2>&1
        b=$(date +%s%N)
        echo $(((b - a) / 1000000))
    done | sort -n | sed -n 3p | {
        read -r ms
        printf '  %-44s %5s ms\n' "$name" "$ms"
    }
}

ipc() { qs ipc -p "$SHELL_QML" call "$@" >/dev/null 2>&1; }

echo "qsbar profile, $(date '+%Y-%m-%d %H:%M'), $(uname -r)"

if [ "$STATIC_ONLY" = 1 ]; then
    static_audit
    exit 0
fi

# The Quickshell process itself, not an sh or a "qs ipc" with the same path on its command line.
PID=${QSBAR_PID:-}
for candidate in $(pgrep -f -- "-p $SHELL_QML" 2>/dev/null); do
    [ -n "$PID" ] && break
    read -r comm <"/proc/$candidate/comm" 2>/dev/null || continue
    case $comm in
    qs | quickshell | .quickshell* | .qs*) PID=$candidate ;;
    esac
done
if [ -n "$PID" ] && [ -r "/proc/$PID/stat" ]; then
    echo "pid $PID, up for $(ps -o etime= -p "$PID" | tr -d ' ')"
    phase "idle" "$SECS"
    if [ "$UI" = "--ui" ]; then
        ipc overview open
        phase "overview open" $((SECS / 2))
        ipc overview close
        ipc settings open
        phase "settings open" $((SECS / 2))
        ipc settings close
        sleep 1
        phase "post-UI idle" 5
    fi
else
    echo "qsbar not found running with -p $SHELL_QML (set QSBAR_SHELL); skipping the phases."
fi
static_audit

echo
echo "== cost of each external command (median of 5)"
echo " keybinds (per key press):"
bench "qs ipc show (IPC round trip)" qs qs ipc -p "$SHELL_QML" show
echo " overview and monitors:"
bench "hyprctl -j clients" hyprctl hyprctl -j clients
bench "hyprctl -j monitors" hyprctl hyprctl -j monitors
bench "hyprctl -j monitors all" hyprctl hyprctl -j monitors all
echo " network (one read = all four):"
bench "nmcli radio wifi" nmcli nmcli -t radio wifi
bench "nmcli device status" nmcli nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status
bench "nmcli device wifi list" nmcli nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no
bench "nmcli connection show" nmcli nmcli -t -f NAME,TYPE connection show
echo " bluetooth (one full read = all four):"
bench "bluetoothctl show" bluetoothctl timeout 5 bluetoothctl show
bench "bluetoothctl devices Connected" bluetoothctl timeout 5 bluetoothctl devices Connected
bench "bluetoothctl devices Paired" bluetoothctl timeout 5 bluetoothctl devices Paired
bench "bluetoothctl devices" bluetoothctl timeout 5 bluetoothctl devices
echo " brightness, power, recording:"
bench "brightnessctl -m" brightnessctl brightnessctl -m
bench "powerprofilesctl get" powerprofilesctl powerprofilesctl get
bench "powerprofilesctl list" powerprofilesctl powerprofilesctl list
bench "pgrep -f gpu-screen-recorder" pgrep pgrep -f gpu-screen-recorder
echo " settings pages (once per visit, or per search):"
bench "awww query" awww awww query
bench "find over the wallpapers" find find -L "$WALLPAPERS" -maxdepth 1 -type f
bench "gsettings list-recursively interface" gsettings gsettings list-recursively org.gnome.desktop.interface
bench "fc-list : family" fc-list fc-list : family
bench "fc-list :spacing=mono family" fc-list fc-list :spacing=mono family
bench "awk over every .desktop" awk sh -c 'IFS=:; for d in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do [ -d "$d/applications" ] && find -L "$d/applications" -name "*.desktop" -type f -exec awk "/^MimeType=/" {} +; done'
bench "gio mime (x8 per read)" gio gio mime x-scheme-handler/https

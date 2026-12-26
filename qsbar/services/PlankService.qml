pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "root:/config"

// Manages pinned apps, running Hyprland windows, system icon-theme lookup, drag-reorder/drop, and launch state for Plank.
Singleton {
    id: root

    // Safe fallbacks if Settings does not yet define Plank properties.
    readonly property bool enabled: Settings.plankEnabled !== undefined ? Boolean(Settings.plankEnabled) : false
    readonly property bool autoHide: Settings.plankAutoHide !== undefined ? Boolean(Settings.plankAutoHide) : false
    readonly property bool reservesSpace: !root.autoHide && !Settings.plankOverWindows
    readonly property bool perMonitor: Settings.plankPerMonitor
    readonly property int iconSize: Settings.plankIconSize !== undefined ? Math.max(28, Math.min(72, Math.round(Number(Settings.plankIconSize) || 44))) : 44
    readonly property string position: {
        const raw = Settings.plankPosition !== undefined ? String(Settings.plankPosition).toLowerCase() : "bottom";
        return (raw === "left" || raw === "right" || raw === "bottom") ? raw : "bottom";
    }
    readonly property real magnification: Settings.plankMagnification !== undefined ? Math.max(1.0, Math.min(1.6, Number(Settings.plankMagnification) || 1.25)) : 1.25
    readonly property real dockOpacity: Settings.plankOpacity !== undefined ? Math.max(0.0, Math.min(1.0, Number(Settings.plankOpacity))) : 0.72
    readonly property int dockRadius: Settings.plankRadius !== undefined ? Math.max(0, Math.min(28, Math.round(Number(Settings.plankRadius)))) : 18
    readonly property int dockSpacing: Settings.plankSpacing !== undefined ? Math.max(2, Math.min(16, Math.round(Number(Settings.plankSpacing) || 8))) : 8
    readonly property bool showTooltips: Settings.plankShowTooltips !== undefined ? Boolean(Settings.plankShowTooltips) : true
    readonly property bool showRunningDots: Settings.plankShowRunningDots !== undefined ? Boolean(Settings.plankShowRunningDots) : true
    readonly property bool macBorder: Settings.macBorderDecoration !== undefined ? Boolean(Settings.macBorderDecoration) : true
    readonly property bool keepMouse: Settings.plankKeepMouse !== undefined ? Boolean(Settings.plankKeepMouse) : false
    readonly property bool openNewWorkspace: Settings.plankOpenNewWorkspace !== undefined ? Boolean(Settings.plankOpenNewWorkspace) : false

    property var defaultPinnedApps: ["firefox", "kitty", "luciole"]
    property var persistedPins: []
    property bool pinsLoaded: false
    property string _lastPinsWritten: ""

    readonly property var pinnedApps: {
        if (root.pinsLoaded)
            return root.persistedPins;
        if (Settings.plankPinnedApps !== undefined && Array.isArray(Settings.plankPinnedApps))
            return Settings.plankPinnedApps;
        return root.defaultPinnedApps;
    }

    // Active system icon theme from SystemTheme (theme.lua or gsettings live value).
    readonly property string activeIconTheme: {
        if (SystemTheme.iconTheme && SystemTheme.iconTheme !== "")
            return SystemTheme.iconTheme;
        if (SystemTheme.live && SystemTheme.live["icon-theme"])
            return String(SystemTheme.live["icon-theme"]);
        return "";
    }

    // Icon cache: { iconName: "file:///abs/path" | "" }, cleared when activeIconTheme changes.
    property var iconCache: ({})
    property var pendingIcons: ({})

    // Raw hyprctl clients list and launching map { key: { startedAt, prevCount } }.
    property var clients: []
    property var launchingApps: ({})
    property int revision: 0

    // Fast shell script to resolve icon names against the active system icon theme, its Inherits chain, hicolor, and pixmaps.
    readonly property string iconResolveScript: `theme="$1"; shift
dirs="$HOME/.local/share/icons:$HOME/.icons:/usr/local/share/icons:/usr/share/icons:$HOME/.local/share/flatpak/exports/share/icons:/var/lib/flatpak/exports/share/icons"
themes=""
if [ -n "$theme" ]; then
    themes="$theme"
    IFS=:
    for base in $dirs; do
        if [ -f "$base/$theme/index.theme" ]; then
            inh=$(sed -n 's/^Inherits=//p' "$base/$theme/index.theme" | head -n 1 | tr ',' ':')
            if [ -n "$inh" ]; then
                themes="$themes:$inh"
            fi
            break
        fi
    done
fi
themes="$themes:hicolor"
subdirs="scalable/apps:128x128/apps:96x96/apps:64x64/apps:48x48/apps:256x256/apps:apps/scalable:apps/128:apps/96:apps/64:apps/48:symbolic/apps:scalable/categories:48x48/categories:scalable/mimetypes"
for name in "$@"; do
    found=""
    IFS=:
    for t in $themes; do
        [ -n "$t" ] || continue
        for base in $dirs; do
            [ -d "$base/$t" ] || continue
            for sub in $subdirs; do
                d="$base/$t/$sub"
                [ -d "$d" ] || continue
                for ext in svg png webp xpm; do
                    if [ -f "$d/$name.$ext" ]; then
                        found="$d/$name.$ext"
                        break 4
                    fi
                done
            done
        done
    done
    if [ -z "$found" ]; then
        for ext in svg png xpm; do
            if [ -f "/usr/share/pixmaps/$name.$ext" ]; then
                found="/usr/share/pixmaps/$name.$ext"
                break
            fi
        done
    fi
    printf '%s\\t%s\\n' "$name" "$found"
done`

    // Unified list of dock entries: pinned apps, optional separator, then unpinned running apps.
    readonly property var dockItems: root.itemsOn(-1)

    // The same list with only the windows of one monitor, by its Hyprland id, or of all of them with -1.
    function itemsOn(monitor: int): var {
        const _rev = root.revision;
        const _pinned = root.pinnedApps;
        const _clients = root.clients;
        const _launching = root.launchingApps;
        const _cache = root.iconCache;
        const _apps = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        void (_rev);
        void (_cache);
        void (_apps);

        const here = win => monitor < 0 || win.monitor === monitor;
        const groups = {};
        const groupOrder = [];

        for (let i = 0; i < _clients.length; i++) {
            const c = _clients[i];
            if (!c || !c.address || !c.mapped)
                continue;
            const cls = String(c["class"] || c.initialClass || "").trim();
            if (cls === "")
                continue;

            const entry = root.lookupEntry(cls);
            const key = root.normalizeKey(entry && entry.id ? entry.id : cls);

            if (!groups[key]) {
                groups[key] = {
                    key: key,
                    appId: entry && entry.id ? String(entry.id) : cls,
                    rawClass: cls,
                    entry: entry,
                    windows: []
                };
                groupOrder.push(key);
            }

            groups[key].windows.push({
                address: String(c.address),
                pid: Number(c.pid || 0),
                title: String(c.title || cls),
                workspaceId: c.workspace ? Number(c.workspace.id) : 0,
                monitor: Number(c.monitor !== undefined ? c.monitor : -1),
                focusHistoryID: Number(c.focusHistoryID !== undefined ? c.focusHistoryID : 999),
                focused: Number(c.focusHistoryID) === 0
            });
        }

        for (let i = 0; i < groupOrder.length; i++)
            groups[groupOrder[i]].windows.sort((a, b) => a.focusHistoryID - b.focusHistoryID);

        const pinnedSection = [];
        const claimedKeys = {};

        for (let i = 0; i < _pinned.length; i++) {
            const rawPin = String(_pinned[i] || "").trim();
            if (rawPin === "")
                continue;

            const entry = root.lookupEntry(rawPin);
            const key = root.normalizeKey(entry && entry.id ? entry.id : rawPin);
            if (claimedKeys[key])
                continue;

            const altKey = root.normalizeKey(rawPin);
            const grp = groups[key] || groups[altKey] || null;

            // Omit uninstalled pinned apps (when DesktopEntries is populated and app is not running).
            if (!entry && !grp && _apps.length > 0)
                continue;

            claimedKeys[key] = true;
            if (grp)
                claimedKeys[grp.key] = true;

            const resolvedEntry = entry || (grp ? grp.entry : null);
            const displayName = resolvedEntry && resolvedEntry.name ? String(resolvedEntry.name) : root.prettyName(rawPin);
            const execCmd = root.formatCommand(resolvedEntry, rawPin);
            const iconUrl = root.resolveIcon(resolvedEntry, rawPin);
            const wins = grp ? grp.windows.filter(here) : [];

            pinnedSection.push({
                isSeparator: false,
                key: key,
                appId: rawPin,
                pinIndex: pinnedSection.length,
                rawPinIndex: i,
                name: displayName,
                icon: iconUrl,
                exec: execCmd,
                pinned: true,
                running: wins.length > 0,
                focused: wins.some(w => w.focused),
                windowCount: wins.length,
                openCount: grp ? grp.windows.length : 0,
                windows: wins,
                launching: Boolean(_launching[key] || _launching[altKey])
            });
        }

        const runningSection = [];
        for (let i = 0; i < groupOrder.length; i++) {
            const gKey = groupOrder[i];
            if (claimedKeys[gKey])
                continue;
            const grp = groups[gKey];
            const wins = grp.windows.filter(here);
            if (wins.length === 0)
                continue;
            const resolvedEntry = grp.entry;
            const displayName = resolvedEntry && resolvedEntry.name ? String(resolvedEntry.name) : root.prettyName(grp.rawClass);
            const execCmd = root.formatCommand(resolvedEntry, grp.rawClass);
            const iconUrl = root.resolveIcon(resolvedEntry, grp.rawClass);

            runningSection.push({
                isSeparator: false,
                key: gKey,
                appId: grp.appId,
                pinIndex: -1,
                name: displayName,
                icon: iconUrl,
                exec: execCmd,
                pinned: false,
                running: true,
                focused: wins.some(w => w.focused),
                windowCount: wins.length,
                openCount: grp.windows.length,
                windows: wins,
                launching: Boolean(_launching[gKey])
            });
        }

        const result = [];
        for (let i = 0; i < pinnedSection.length; i++)
            result.push(pinnedSection[i]);

        if (pinnedSection.length > 0 && runningSection.length > 0) {
            result.push({
                isSeparator: true,
                key: "__plank_separator__"
            });
        }

        for (let i = 0; i < runningSection.length; i++)
            result.push(runningSection[i]);

        return result;
    }

    // Lazy flag: desktop app catalog for "+ Pin App..." is only scanned while pinPicker is open.
    property bool catalogLoaded: false

    // Installed desktop apps not currently pinned, for the "+ Pin App" picker.
    readonly property var unpinnedInstalledApps: {
        if (!root.catalogLoaded)
            return [];
        const _pinned = root.pinnedApps;
        const _rev = root.revision;
        void (_rev);

        const pinnedSet = {};
        for (let i = 0; i < _pinned.length; i++) {
            const norm = root.normalizeKey(_pinned[i]);
            pinnedSet[norm] = true;
            const e = root.lookupEntry(_pinned[i]);
            if (e && e.id)
                pinnedSet[root.normalizeKey(e.id)] = true;
        }

        const raw = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        const list = [];
        const seen = {};
        for (let i = 0; i < raw.length; i++) {
            const entry = raw[i];
            if (!entry || entry.noDisplay)
                continue;
            const name = String(entry.name || "").trim();
            const id = String(entry.id || "").trim();
            if (name === "" || id === "")
                continue;
            const norm = root.normalizeKey(id);
            if (seen[norm] || pinnedSet[norm])
                continue;
            seen[norm] = true;
            list.push({
                id: id,
                name: name,
                icon: root.resolveIcon(entry, id)
            });
        }
        list.sort((a, b) => a.name.localeCompare(b.name));
        return list;
    }

    function normalizeKey(value: string): string {
        return String(value || "").trim().toLowerCase().replace(/\.desktop$/, "");
    }

    function prettyName(raw: string): string {
        const cleaned = String(raw || "").replace(/\.desktop$/, "").split(".").pop();
        if (!cleaned)
            return "Application";
        return cleaned.charAt(0).toUpperCase() + cleaned.slice(1);
    }

    function lookupEntry(identifier: string): var {
        const id = String(identifier || "").trim();
        if (id === "")
            return null;

        const norm = root.normalizeKey(id);
        const rawApps = DesktopEntries.applications ? DesktopEntries.applications.values : [];

        for (let i = 0; i < rawApps.length; i++) {
            const entry = rawApps[i];
            if (!entry)
                continue;
            if (root.normalizeKey(entry.id || "") === norm)
                return entry;
        }

        for (let i = 0; i < rawApps.length; i++) {
            const entry = rawApps[i];
            if (!entry)
                continue;
            const entryNorm = root.normalizeKey(entry.id || "");
            const entryName = String(entry.name || "").trim().toLowerCase();
            if (entryName === norm || entryNorm.endsWith("." + norm))
                return entry;
        }

        return DesktopEntries.heuristicLookup(id) || null;
    }

    function queueIconLookup(iconName: string): void {
        if (!iconName || iconName === "" || root.iconCache[iconName] !== undefined || root.pendingIcons[iconName])
            return;
        root.pendingIcons[iconName] = true;
        iconBatchTimer.restart();
    }

    function resolveIcon(entry: var, fallbackId: string): string {
        const raw = entry && entry.icon ? String(entry.icon).trim() : "";
        const cleaned = raw.replace(/^image:\/\/icon\//, "").split("?")[0].trim();

        if (cleaned !== "") {
            if (cleaned.startsWith("/"))
                return "file://" + cleaned;
            if (cleaned.startsWith("file://"))
                return cleaned;

            const cached = root.iconCache[cleaned];
            if (cached !== undefined && cached !== "")
                return cached;
            if (cached === undefined)
                root.queueIconLookup(cleaned);

            const qtResolved = Quickshell.iconPath(cleaned, true);
            if (qtResolved !== "")
                return qtResolved;
        }

        const fallback = root.normalizeKey(fallbackId);
        if (fallback !== "") {
            const cachedFb = root.iconCache[fallback];
            if (cachedFb !== undefined && cachedFb !== "")
                return cachedFb;
            if (cachedFb === undefined)
                root.queueIconLookup(fallback);

            const byId = Quickshell.iconPath(fallback, true);
            if (byId !== "")
                return byId;
        }

        return Quickshell.iconPath("application-x-executable", true);
    }

    function formatCommand(entry: var, fallbackId: string): string {
        if (entry && entry.command && entry.command.length > 0) {
            const fieldCodes = /^%[fFuUdDnNickvm]$|^@@u?$|^@@$/;
            const parts = [];
            for (let i = 0; i < entry.command.length; i++) {
                const arg = String(entry.command[i] || "");
                if (arg === "" || fieldCodes.test(arg))
                    continue;
                parts.push(/\s/.test(arg) ? '"' + arg.split('"').join('\\"') + '"' : arg);
            }
            const cmd = parts.join(" ");
            if (cmd !== "")
                return entry.runInTerminal ? "kitty -1 " + cmd : cmd;
        }
        return String(fallbackId || "").replace(/\.desktop$/, "");
    }

    function setLaunching(key: string, prevCount: int): void {
        const next = Object.assign({}, root.launchingApps);
        next[key] = {
            startedAt: Date.now(),
            prevCount: prevCount
        };
        root.launchingApps = next;
        launchCleanupTimer.restart();
    }

    // Focus a running client reliably (works on both Hyprland Lua and classic configs, across workspaces, with optional cursor:no_warps).
    readonly property string focusScript: `using_lua="$1"
keep_mouse="$2"
ws="$3"
addr="$4"
prev="0"
if [ "$keep_mouse" = "1" ]; then
    prev=$(hyprctl getoption cursor:no_warps -j 2>/dev/null | sed -n 's/.*"int"[[:space:]]*:[[:space:]]*\\([0-9]*\\).*/\\1/p' | head -n 1)
    [ -n "$prev" ] || prev="0"
    if [ "$using_lua" = "1" ]; then
        hyprctl eval 'hl.config({ cursor = { no_warps = true } })' >/dev/null 2>&1 || true
    else
        hyprctl keyword cursor:no_warps 1 >/dev/null 2>&1 || true
    fi
fi
if [ "$using_lua" = "1" ]; then
    if [ -n "$ws" ] && [ "$ws" -gt 0 ] 2>/dev/null; then
        hyprctl dispatch "hl.dsp.focus({ workspace = '$ws' })" >/dev/null 2>&1 || true
    fi
    hyprctl dispatch "hl.dsp.focus({ window = 'address:$addr' })" >/dev/null 2>&1 || true
else
    if [ -n "$ws" ] && [ "$ws" -gt 0 ] 2>/dev/null; then
        hyprctl dispatch workspace "$ws" >/dev/null 2>&1 || true
    fi
    hyprctl dispatch focuswindow "address:$addr" >/dev/null 2>&1 || true
fi
if [ "$keep_mouse" = "1" ] && [ "$prev" != "1" ]; then
    sleep 0.08
    if [ "$using_lua" = "1" ]; then
        hyprctl eval 'hl.config({ cursor = { no_warps = false } })' >/dev/null 2>&1 || true
    else
        hyprctl keyword cursor:no_warps 0 >/dev/null 2>&1 || true
    fi
fi`

    // Query live hyprctl clients for the lowest positive workspace ID (1, 2, 3, ...) with ZERO open windows, switch to it, and launch.
    readonly property string launchWorkspaceScript: `using_lua="$1"
keep_mouse="$2"
mode="$3"
target="$4"
ws=$(hyprctl -j clients 2>/dev/null | python3 -c '
import json, sys
try:
    clients = json.load(sys.stdin)
except Exception:
    clients = []
used = set()
for c in clients:
    if not isinstance(c, dict):
        continue
    if c.get("mapped") is False:
        continue
    w = c.get("workspace")
    if isinstance(w, dict):
        wid = w.get("id", 0)
        if isinstance(wid, int) and wid > 0:
            used.add(wid)
n = 1
while n in used:
    n += 1
print(n)
' 2>/dev/null)
[ -n "$ws" ] || ws="1"
prev="0"
if [ "$keep_mouse" = "1" ]; then
    prev=$(hyprctl getoption cursor:no_warps -j 2>/dev/null | sed -n 's/.*"int"[[:space:]]*:[[:space:]]*\\([0-9]*\\).*/\\1/p' | head -n 1)
    [ -n "$prev" ] || prev="0"
    if [ "$using_lua" = "1" ]; then
        hyprctl eval 'hl.config({ cursor = { no_warps = true } })' >/dev/null 2>&1 || true
    else
        hyprctl keyword cursor:no_warps 1 >/dev/null 2>&1 || true
    fi
fi
if [ "$using_lua" = "1" ]; then
    hyprctl dispatch "hl.dsp.focus({ workspace = '$ws' })" >/dev/null 2>&1 || true
else
    hyprctl dispatch workspace "$ws" >/dev/null 2>&1 || true
fi
sleep 0.06
if [ "$mode" = "cmd" ]; then
    if [ "$using_lua" = "1" ]; then
        sh -c "$target" >/dev/null 2>&1 &
    else
        hyprctl dispatch exec "[workspace $ws] $target" >/dev/null 2>&1 || sh -c "$target" >/dev/null 2>&1 &
    fi
else
    gtk-launch "$target" >/dev/null 2>&1 &
fi
if [ "$keep_mouse" = "1" ] && [ "$prev" != "1" ]; then
    sleep 0.08
    if [ "$using_lua" = "1" ]; then
        hyprctl eval 'hl.config({ cursor = { no_warps = false } })' >/dev/null 2>&1 || true
    else
        hyprctl keyword cursor:no_warps 0 >/dev/null 2>&1 || true
    fi
fi`

    // Close specific target window addresses directly (never closing the currently focused window by mistake), optionally terminating PIDs.
    readonly property string closeQuitScript: `mode="$1"; shift
for token in "$@"; do
    case "$token" in
        addr:0x*)
            addr="\${token#addr:}"
            hyprctl dispatch closewindow "address:$addr" >/dev/null 2>&1 || true
            ;;
        pid:*)
            if [ "$mode" = "quit" ]; then
                pid="\${token#pid:}"
                [ "$pid" -gt 1 ] 2>/dev/null && kill -TERM "$pid" 2>/dev/null || true
            fi
            ;;
    esac
done`

    function focusClient(win: var): void {
        if (!win || !Hypr.isAddress(win.address))
            return;
        const addr = String(win.address);
        const wsId = win.workspaceId !== undefined && Number(win.workspaceId) > 0 ? Number(win.workspaceId) : 0;

        if (root.keepMouse) {
            Quickshell.execDetached([
                "sh",
                "-c",
                root.focusScript,
                "qsbar-plank-focus",
                Hyprland.usingLua ? "1" : "0",
                "1",
                wsId > 0 ? String(wsId) : "",
                addr
            ]);
            return;
        }

        if (wsId > 0)
            Hypr.focusWorkspace(wsId);
        Hypr.focusWindow(addr);
    }

    function launchItem(item: var): void {
        if (!item || item.isSeparator)
            return;
        root.setLaunching(item.key, item.openCount || 0);
        const cmd = String(item.exec || "").trim();

        if (root.openNewWorkspace) {
            if (cmd !== "") {
                Quickshell.execDetached([
                    "sh",
                    "-c",
                    root.launchWorkspaceScript,
                    "qsbar-plank-launch",
                    Hyprland.usingLua ? "1" : "0",
                    root.keepMouse ? "1" : "0",
                    "cmd",
                    cmd
                ]);
            } else if (item.appId) {
                Quickshell.execDetached([
                    "sh",
                    "-c",
                    root.launchWorkspaceScript,
                    "qsbar-plank-launch",
                    Hyprland.usingLua ? "1" : "0",
                    root.keepMouse ? "1" : "0",
                    "desktop",
                    String(item.appId)
                ]);
            }
            return;
        }

        if (cmd !== "")
            Quickshell.execDetached(["sh", "-c", cmd]);
        else if (item.appId)
            Quickshell.execDetached(["gtk-launch", String(item.appId)]);
    }

    // The app's windows on this monitor first, then the rest, each part from the most recent to the oldest.
    function windowsFrom(item: var, monitor: int): var {
        const wins = item.windows || [];
        return wins.filter(w => w.monitor === monitor).concat(wins.filter(w => w.monitor !== monitor));
    }

    // monitor is the Hyprland id of the one whose Plank was clicked.
    function activateItem(item: var, monitor: int): void {
        if (!item || item.isSeparator)
            return;
        const wins = root.windowsFrom(item, monitor);
        if (wins.length === 0) {
            root.launchItem(item);
            return;
        }

        // Already in this app: go to the next one instead of staying where I am.
        root.focusClient(wins.find(w => !w.focused) || wins[0]);
    }

    function closeAddresses(addresses: var): void {
        if (!Array.isArray(addresses) || addresses.length === 0)
            return;
        const args = ["sh", "-c", root.closeQuitScript, "qsbar-plank-close", "close"];
        for (let i = 0; i < addresses.length; i++) {
            const addr = String(addresses[i] || "");
            if (Hypr.isAddress(addr))
                args.push("addr:" + addr);
        }
        if (args.length <= 5)
            return;
        Quickshell.execDetached(args);
        settleTimer.restart();
    }

    function quitApp(addresses: var, pids: var): void {
        const args = ["sh", "-c", root.closeQuitScript, "qsbar-plank-quit", "quit"];
        const seenAddr = {};
        if (Array.isArray(addresses)) {
            for (let i = 0; i < addresses.length; i++) {
                const addr = String(addresses[i] || "");
                if (Hypr.isAddress(addr) && !seenAddr[addr]) {
                    seenAddr[addr] = true;
                    args.push("addr:" + addr);
                }
            }
        }
        const seenPid = {};
        if (Array.isArray(pids)) {
            for (let i = 0; i < pids.length; i++) {
                const p = Math.round(Number(pids[i]) || 0);
                if (p > 1 && !seenPid[p]) {
                    seenPid[p] = true;
                    args.push("pid:" + String(p));
                }
            }
        }
        if (args.length <= 5)
            return;
        Quickshell.execDetached(args);
        settleTimer.restart();
    }

    function closeItem(item: var): void {
        if (!item || item.isSeparator || !item.windows || item.windows.length === 0)
            return;
        root.closeAddresses([item.windows[0].address]);
    }

    function closeAllWindows(item: var): void {
        if (!item || item.isSeparator || !item.windows || item.windows.length === 0)
            return;
        root.closeAddresses(item.windows.map(w => w.address));
    }

    function quitItem(item: var): void {
        if (!item || item.isSeparator || !item.windows || item.windows.length === 0)
            return;
        root.quitApp(item.windows.map(w => w.address), item.windows.map(w => w.pid));
    }

    function writePinned(next: var): void {
        const clean = [];
        const seen = {};
        if (Array.isArray(next)) {
            for (let i = 0; i < next.length; i++) {
                const entry = String(next[i] || "").trim();
                if (entry === "")
                    continue;
                const norm = root.normalizeKey(entry);
                if (seen[norm])
                    continue;
                seen[norm] = true;
                clean.push(entry);
            }
        }
        root.persistedPins = clean;
        root.pinsLoaded = true;
        const serialized = JSON.stringify({ pinned: clean }) + "\n";
        root._lastPinsWritten = serialized;
        pinsFile.setText(serialized);
        if (Settings.plankPinnedApps !== undefined)
            Settings.plankPinnedApps = clean;
        root.revision++;
    }

    function pinAppId(appId: string): bool {
        const clean = String(appId || "").trim();
        if (clean === "")
            return false;
        const norm = root.normalizeKey(clean);
        const current = (root.pinnedApps || []).slice();
        for (let i = 0; i < current.length; i++) {
            if (root.normalizeKey(current[i]) === norm)
                return false;
        }
        root.writePinned(current.concat([clean]));
        return true;
    }

    function togglePin(item: var): void {
        if (!item || item.isSeparator)
            return;
        const targetNorm = root.normalizeKey(item.appId || item.key);
        const current = (root.pinnedApps || []).slice();
        const filtered = current.filter(entry => root.normalizeKey(entry) !== targetNorm && root.normalizeKey(entry) !== item.key);

        if (filtered.length < current.length)
            root.writePinned(filtered);
        else
            root.writePinned(current.concat([String(item.appId || item.key)]));
    }

    readonly property int visiblePinnedCount: {
        let count = 0;
        const list = root.dockItems || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].pinned)
                count++;
        }
        return count;
    }

    function movePinnedApp(fromVisibleIndex: int, toVisibleIndex: int): void {
        if (fromVisibleIndex === toVisibleIndex)
            return;
        const visiblePins = (root.dockItems || []).filter(it => it && !it.isSeparator && it.pinned);
        if (fromVisibleIndex < 0 || fromVisibleIndex >= visiblePins.length || toVisibleIndex < 0 || toVisibleIndex >= visiblePins.length)
            return;
        const fromRaw = visiblePins[fromVisibleIndex].rawPinIndex;
        const toRaw = visiblePins[toVisibleIndex].rawPinIndex;
        const current = (root.pinnedApps || []).slice();
        if (fromRaw < 0 || fromRaw >= current.length || toRaw < 0 || toRaw >= current.length)
            return;
        const moved = current.splice(fromRaw, 1)[0];
        current.splice(toRaw, 0, moved);
        root.writePinned(current);
    }

    function pinAppAt(appId: string, visibleInsertIndex: int): bool {
        const clean = String(appId || "").trim();
        if (clean === "")
            return false;
        const norm = root.normalizeKey(clean);
        const current = (root.pinnedApps || []).slice();
        for (let i = 0; i < current.length; i++) {
            if (root.normalizeKey(current[i]) === norm)
                return false;
        }
        const visiblePins = (root.dockItems || []).filter(it => it && !it.isSeparator && it.pinned);
        let rawInsert = current.length;
        if (visibleInsertIndex <= 0)
            rawInsert = 0;
        else if (visibleInsertIndex < visiblePins.length)
            rawInsert = visiblePins[visibleInsertIndex].rawPinIndex;
        current.splice(rawInsert, 0, clean);
        root.writePinned(current);
        return true;
    }

    // Pin dropped .desktop files or app identifiers dragged onto the dock.
    function handleDrop(urls: var, text: string): bool {
        const candidates = [];
        if (urls && urls.length > 0) {
            for (let i = 0; i < urls.length; i++)
                candidates.push(String(urls[i]));
        } else if (text && String(text).trim() !== "") {
            const lines = String(text).trim().split(/\r?\n/);
            for (let i = 0; i < lines.length; i++)
                candidates.push(lines[i].trim());
        }

        let pinnedAny = false;
        for (let i = 0; i < candidates.length; i++) {
            let raw = candidates[i];
            if (!raw)
                continue;
            raw = raw.replace(/^file:\/\//, "");
            try {
                raw = decodeURIComponent(raw);
            } catch (e) {
            }
            const base = raw.split("/").pop();
            if (!base)
                continue;
            if (base.endsWith(".desktop")) {
                const desktopId = base.replace(/\.desktop$/, "");
                if (root.pinAppId(desktopId))
                    pinnedAny = true;
            } else {
                const matched = root.lookupEntry(base);
                if (matched && matched.id && root.pinAppId(String(matched.id)))
                    pinnedAny = true;
            }
        }
        return pinnedAny;
    }

    function refreshClients(): void {
        if (!root.enabled)
            return;
        if (!clientsProcess.running)
            clientsProcess.running = true;
    }

    function reconcileLaunching(newClients: var): void {
        const keys = Object.keys(root.launchingApps);
        if (keys.length === 0)
            return;

        const counts = {};
        for (let i = 0; i < newClients.length; i++) {
            const c = newClients[i];
            if (!c || !c.mapped)
                continue;
            const cls = String(c["class"] || c.initialClass || "").trim();
            if (cls === "")
                continue;
            const entry = root.lookupEntry(cls);
            const k1 = root.normalizeKey(cls);
            const k2 = entry && entry.id ? root.normalizeKey(entry.id) : k1;
            counts[k1] = (counts[k1] || 0) + 1;
            if (k2 !== k1)
                counts[k2] = (counts[k2] || 0) + 1;
        }

        const now = Date.now();
        let changed = false;
        const next = Object.assign({}, root.launchingApps);

        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const info = next[k];
            const countNow = counts[k] || 0;
            if (!info || countNow > info.prevCount || (now - info.startedAt) >= 4000) {
                delete next[k];
                changed = true;
            }
        }

        if (changed)
            root.launchingApps = next;
    }

    onActiveIconThemeChanged: {
        root.iconCache = {};
        root.pendingIcons = {};
        root.revision++;
    }

    Component.onCompleted: {
        if (root.enabled)
            root.refreshClients();
    }

    onEnabledChanged: {
        if (root.enabled) {
            root.refreshClients();
        } else {
            root.clients = [];
            root.iconCache = {};
            root.pendingIcons = {};
            root.launchingApps = {};
            root.revision++;
        }
    }

    FileView {
        id: pinsFile

        path: Quickshell.statePath("plank-pins.json")
        watchChanges: true
        printErrors: false

        onFileChanged: pinsFile.reload()

        onLoaded: {
            const raw = pinsFile.text();
            if (raw === root._lastPinsWritten && root.pinsLoaded)
                return;
            try {
                const parsed = JSON.parse(raw);
                let list = null;
                if (Array.isArray(parsed))
                    list = parsed;
                else if (parsed && Array.isArray(parsed.pinned))
                    list = parsed.pinned;
                if (list !== null) {
                    const clean = list.map(v => String(v || "").trim()).filter(v => v !== "");
                    root.persistedPins = clean;
                    root.pinsLoaded = true;
                    if (Settings.plankPinnedApps !== undefined)
                        Settings.plankPinnedApps = clean;
                    root.revision++;
                    return;
                }
            } catch (error) {
                console.warn("qsbar: PlankService could not parse plank-pins.json:", error);
            }
            const seed = (Settings.plankPinnedApps !== undefined && Array.isArray(Settings.plankPinnedApps)) ? Settings.plankPinnedApps.slice() : root.defaultPinnedApps.slice();
            root.writePinned(seed);
        }

        onLoadFailed: {
            const seed = (Settings.plankPinnedApps !== undefined && Array.isArray(Settings.plankPinnedApps)) ? Settings.plankPinnedApps.slice() : root.defaultPinnedApps.slice();
            root.writePinned(seed);
        }
    }

    readonly property var relevantHyprEvents: ({
        openwindow: true,
        closewindow: true,
        activewindow: true,
        activewindowv2: true,
        movewindow: true,
        movewindowv2: true,
        moveworkspace: true,
        moveworkspacev2: true,
        changefloatingmode: true,
        fullscreen: true
    })

    Connections {
        target: Hyprland

        function onRawEvent(event: var): void {
            if (!root.enabled || !event)
                return;
            if (root.relevantHyprEvents[String(event.name || "")])
                settleTimer.restart();
        }
    }

    Timer {
        id: settleTimer
        interval: 90
        onTriggered: root.refreshClients()
    }

    Timer {
        id: iconBatchTimer
        interval: 40
        onTriggered: {
            if (iconResolverProcess.running) {
                iconBatchTimer.restart();
                return;
            }
            const names = Object.keys(root.pendingIcons);
            if (names.length === 0)
                return;
            root.pendingIcons = {};
            iconResolverProcess.command = ["sh", "-c", root.iconResolveScript, "qsbar-plank-icons", root.activeIconTheme].concat(names);
            iconResolverProcess.running = true;
        }
    }

    Process {
        id: iconResolverProcess

        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.iconCache);
                let changed = false;
                const lines = this.text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i];
                    if (!line)
                        continue;
                    const tab = line.indexOf("\t");
                    if (tab < 1)
                        continue;
                    const name = line.slice(0, tab);
                    const filePath = line.slice(tab + 1).trim();
                    const url = filePath !== "" ? ("file://" + filePath) : "";
                    if (next[name] !== url) {
                        next[name] = url;
                        changed = true;
                    }
                }
                if (changed) {
                    root.iconCache = next;
                    root.revision++;
                }
            }
        }
    }

    Timer {
        id: launchCleanupTimer
        interval: 400
        repeat: true
        running: Object.keys(root.launchingApps).length > 0

        onTriggered: {
            const now = Date.now();
            const keys = Object.keys(root.launchingApps);
            let changed = false;
            const next = Object.assign({}, root.launchingApps);
            for (let i = 0; i < keys.length; i++) {
                const k = keys[i];
                if (!next[k] || (now - next[k].startedAt) >= 4000) {
                    delete next[k];
                    changed = true;
                }
            }
            if (changed)
                root.launchingApps = next;
        }
    }

    Process {
        id: clientsProcess

        command: ["hyprctl", "-j", "clients"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parsed = JSON.parse(this.text);
                    if (!Array.isArray(parsed))
                        return;
                    root.clients = parsed;
                    root.reconcileLaunching(parsed);
                    root.revision++;
                } catch (error) {
                    console.warn("qsbar: PlankService could not read hyprctl clients:", error);
                }
            }
        }
    }
}

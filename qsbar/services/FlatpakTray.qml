pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Manages `flatpak override --user --talk-name=org.kde.StatusNotifierWatcher` globally and per app.
Singleton {
    id: root

    property bool available: true
    property bool busy: false
    property bool loaded: false
    property string lastError: ""

    property bool globalEnabled: false
    // [{ id, name, enabled }]
    property var apps: []

    readonly property string busName: "org.kde.StatusNotifierWatcher"

    readonly property string readScript: `command -v flatpak >/dev/null 2>&1 || exit 127
export LC_ALL=C
echo "#global"
flatpak override --user --show 2>/dev/null || true
echo "#apps"
flatpak list --app --columns=application,name 2>/dev/null | while IFS="$(printf '\\t')" read -r app_id app_name; do
    [ -n "$app_id" ] || continue
    ov=$(flatpak override --user --show "$app_id" 2>/dev/null || true)
    state="off"
    if printf '%s\n' "$ov" | grep -qE '^org\\.kde\\.StatusNotifierWatcher=talk$'; then
        state="on"
    fi
    printf '%s\t%s\t%s\n' "$app_id" "$app_name" "$state"
done
exit 0`

    function refresh(): void {
        if (readProcess.running)
            return;
        root.lastError = "";
        readProcess.running = true;
    }

    function setGlobal(enable: bool): void {
        if (mutateProcess.running || !root.available)
            return;
        root.busy = true;
        root.lastError = "";
        const flag = enable ? ("--talk-name=" + root.busName) : ("--no-talk-name=" + root.busName);
        mutateProcess.command = ["flatpak", "override", "--user", flag];
        mutateProcess.running = true;
    }

    function setApp(appId: string, enable: bool): void {
        if (mutateProcess.running || !root.available || !appId)
            return;
        root.busy = true;
        root.lastError = "";
        const flag = enable ? ("--talk-name=" + root.busName) : ("--no-talk-name=" + root.busName);
        mutateProcess.command = ["flatpak", "override", "--user", flag, appId];
        mutateProcess.running = true;
    }

    function setAllApps(enable: bool): void {
        if (mutateProcess.running || !root.available || root.apps.length === 0)
            return;
        root.busy = true;
        root.lastError = "";
        const flag = enable ? ("--talk-name=" + root.busName) : ("--no-talk-name=" + root.busName);
        const args = ["sh", "-c", "flag=\"$1\"; shift; for app in \"$@\"; do flatpak override --user \"$flag\" \"$app\"; done", "qsbar-flatpak-bulk", flag];
        for (const app of root.apps) {
            if (app && app.id)
                args.push(app.id);
        }
        mutateProcess.command = args;
        mutateProcess.running = true;
    }

    function parse(text: string): void {
        let section = "";
        let globalOn = false;
        const appList = [];

        for (const rawLine of text.split("\n")) {
            const line = rawLine.trim();
            if (line === "")
                continue;
            if (line === "#global") {
                section = "global";
                continue;
            }
            if (line === "#apps") {
                section = "apps";
                continue;
            }
            if (section === "global") {
                if (line === root.busName + "=talk")
                    globalOn = true;
            } else if (section === "apps") {
                const parts = rawLine.split("\t");
                if (parts.length >= 3 && parts[0].trim() !== "") {
                    appList.push({
                        id: parts[0].trim(),
                        name: parts[1].trim() !== "" ? parts[1].trim() : parts[0].trim(),
                        enabled: parts[2].trim() === "on"
                    });
                }
            }
        }

        appList.sort((a, b) => a.name.localeCompare(b.name));
        root.globalEnabled = globalOn;
        root.apps = appList;
        root.loaded = true;
    }

    Process {
        id: readProcess

        command: ["sh", "-c", root.readScript, "qsbar-flatpak-tray"]

        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }

        onExited: exitCode => {
            root.available = exitCode !== 127;
            if (!root.available) {
                root.globalEnabled = false;
                root.apps = [];
                root.loaded = true;
            }
        }
    }

    Process {
        id: mutateProcess

        stderr: StdioCollector {
            onStreamFinished: {
                const msg = this.text.trim();
                if (msg !== "")
                    root.lastError = msg.split("\n")[0];
            }
        }

        onExited: {
            root.busy = false;
            root.refresh();
        }
    }
}

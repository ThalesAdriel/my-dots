import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"
import "root:/components"
import "root:/services"

// Bar button to toggle Keyboard Cleaning Lock directly from the top bar.
BarButton {
    id: root

    property bool locked: false

    readonly property int configuredDuration: Settings.keylockDuration !== undefined ? Settings.keylockDuration : 60

    function refreshStatus(): void {
        if (!statusProcess.running)
            statusProcess.running = true;
    }

    function startLock(seconds: int): void {
        Quickshell.execDetached(["qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call", "keylock", "start", String(seconds)]);
        syncTimer.restart();
    }

    function stopLock(): void {
        Quickshell.execDetached(["qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call", "keylock", "stop"]);
        syncTimer.restart();
    }

    function openContextMenu(): void {
        const win = root.QsWindow.window;
        const pos = root.mapToItem(null, 0, root.height);
        const targetScreen = win ? win.screen : null;
        const items = [
            { label: "Lock: Infinite (∞)", action: "lock-0", checked: root.configuredDuration <= 0 },
            { label: "Lock: 30 seconds", action: "lock-30", checked: root.configuredDuration === 30 },
            { label: "Lock: 1 minute", action: "lock-60", checked: root.configuredDuration === 60 },
            { label: "Lock: 2 minutes", action: "lock-120", checked: root.configuredDuration === 120 },
            { label: "Lock: 5 minutes", action: "lock-300", checked: root.configuredDuration === 300 },
            { separator: true },
            { label: "Unlock now", action: "unlock", enabled: root.locked },
            { label: "Hide from bar", action: "hide", destructive: true }
        ];
        contextMenu.openAt(targetScreen, pos.x, Theme.barHeight + 6, items);
    }

    onPrimaryClicked: {
        Quickshell.execDetached(["qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call", "keylock", "toggle"]);
        syncTimer.restart();
    }

    onSecondaryClicked: root.openContextMenu()

    ContextMenu {
        id: contextMenu

        onItemTriggered: item => {
            if (!item || !item.action)
                return;
            if (item.action === "lock-0")
                root.startLock(0);
            else if (item.action === "lock-30")
                root.startLock(30);
            else if (item.action === "lock-60")
                root.startLock(60);
            else if (item.action === "lock-120")
                root.startLock(120);
            else if (item.action === "lock-300")
                root.startLock(300);
            else if (item.action === "unlock")
                root.stopLock();
            else if (item.action === "hide")
                Settings.showKeyboardLock = false;
        }
    }

    Connections {
        target: UiState

        function onKeyboardCaptureChanged(): void {
            syncTimer.restart();
        }
    }

    Timer {
        id: syncTimer

        interval: 80
        onTriggered: root.refreshStatus()
    }

    Process {
        id: statusProcess

        command: ["qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call", "keylock", "status"]

        stdout: StdioCollector {
            onStreamFinished: {
                const out = (this.text || "").trim();
                root.locked = out.startsWith("locked");
            }
        }
    }

    IconStack {
        IconText {
            anchors.centerIn: parent
            text: Glyphs.lock
            color: root.locked ? Theme.accent : Theme.textPrimary
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse && !contextMenu.shown
        text: {
            if (root.locked)
                return "Keyboard locked — click to unlock";
            const d = root.configuredDuration;
            return d <= 0 ? "Keyboard cleaning lock (Infinite)" : ("Keyboard cleaning lock (" + d + "s)");
        }
    }
}

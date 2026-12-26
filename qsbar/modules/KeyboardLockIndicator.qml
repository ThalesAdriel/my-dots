import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

// Bar button to toggle Keyboard Cleaning Lock directly in-process via KeyboardLockService.
BarButton {
    id: root

    readonly property bool locked: KeyboardLockService.locked
    readonly property int configuredDuration: KeyboardLockService.defaultDuration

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

    onPrimaryClicked: KeyboardLockService.toggle()
    onSecondaryClicked: root.openContextMenu()

    ContextMenu {
        id: contextMenu

        onItemTriggered: item => {
            if (!item || !item.action)
                return;
            if (item.action === "lock-0")
                KeyboardLockService.start(0);
            else if (item.action === "lock-30")
                KeyboardLockService.start(30);
            else if (item.action === "lock-60")
                KeyboardLockService.start(60);
            else if (item.action === "lock-120")
                KeyboardLockService.start(120);
            else if (item.action === "lock-300")
                KeyboardLockService.start(300);
            else if (item.action === "unlock")
                KeyboardLockService.stop();
            else if (item.action === "hide")
                Settings.showKeyboardLock = false;
        }
    }

    IconStack {
        glyph: Glyphs.lock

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
                return "Keyboard locked (" + KeyboardLockService.formattedRemaining + ") — click to unlock";
            const d = root.configuredDuration;
            return d <= 0 ? "Keyboard cleaning lock (Infinite)" : ("Keyboard cleaning lock (" + d + "s)");
        }
    }
}

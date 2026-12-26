import QtQuick
import QtTest
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Right clicks an icon of the bar, picks the only thing in its menu and says where that led.
ShellRoot {
    id: root

    property var menu: null

    function findMenu(item: var): var {
        if (item.items !== undefined && item.shown !== undefined)
            return item;
        for (const child of item.data || []) {
            const found = root.findMenu(child);
            if (found)
                return found;
        }
        return null;
    }

    SettingsWindow {
        id: settings
    }

    FloatingWindow {
        id: window

        Row {
            NetworkIndicator {
                id: network
            }
            BluetoothIndicator {
                id: bluetooth
            }
        }
    }

    TestEvent {
        id: event
    }

    Timer {
        interval: 800
        running: true
        onTriggered: {
            const button = Quickshell.env("TEST_ICON") === "network" ? network : bluetooth;
            const at = button.mapToItem(null, button.width / 2, button.height / 2);
            event.mousePress(window.contentItem, at.x, at.y, Qt.RightButton, Qt.NoModifier, -1);
            event.mouseRelease(window.contentItem, at.x, at.y, Qt.RightButton, Qt.NoModifier, -1);
            root.menu = root.findMenu(button);
            pick.start();
        }
    }

    Timer {
        id: pick

        interval: 300
        onTriggered: {
            console.log("MENU " + root.menu.shown + " " + root.menu.items.map(item => item.label).join());
            if (root.menu.items.length > 0)
                root.menu.items[0].action();
            console.log("SETTINGS " + UiState.settingsOpen + " " + settings.page);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}

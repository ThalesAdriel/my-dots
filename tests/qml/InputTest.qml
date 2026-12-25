import QtQuick
import Quickshell
import "root:/services"
import "root:/modules/settings"

// Clicks the real toggle in the real Keyboard page and lets InputConfig save input.lua.
ShellRoot {
    id: root

    function find(item: var, label: string): var {
        if (item.label === label && item.toggled !== undefined)
            return item;
        for (const child of item.children || []) {
            const found = root.find(child, label);
            if (found)
                return found;
        }
        return null;
    }

    function finish(message: string): void {
        console.log("RESULT " + message);
        Qt.exit(0);
    }

    Item {
        KeyboardPage {
            id: page

            width: 600
        }
    }

    Timer {
        interval: 300
        running: true
        onTriggered: {
            const row = root.find(page, "Invert brightness keys");
            if (!row)
                return root.finish("no toggle");
            const before = row.checked;
            if (Quickshell.env("TEST_ACTION") === "restore")
                InputConfig.restoreDefaults();
            else if (Quickshell.env("TEST_ACTION") === "toggle")
                row.toggled();
            if (Quickshell.env("TEST_ACTION") === "layout") {
                InputConfig.kbLayout = "de";
                InputConfig.kbVariant = "neo";
            }
            console.log("STATE " + before + " " + row.checked);
            done.start();
        }
    }

    // InputConfig waits 300 ms before it writes.
    Timer {
        id: done

        interval: 900
        onTriggered: root.finish("ok")
    }
}

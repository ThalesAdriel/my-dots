import QtQuick
import Quickshell
import "root:/config"
import "root:/services"
import "root:/modules/settings"

// Presses the buttons of the Backup group of the Advanced page, and tells what it says after each.
ShellRoot {
    id: root

    property int step: 0
    readonly property var steps: (Quickshell.env("TEST_STEPS") || "").split(" ")
    readonly property var labels: ({
            export: "Export all settings to it",
            import: "Import all settings from it",
            undo: "Undo the import"
        })

    function find(item: var, label: string): var {
        if (item.label === label && item.triggered !== undefined)
            return item;
        for (const child of item.children || []) {
            const found = root.find(child, label);
            if (found)
                return found;
        }
        return null;
    }

    Item {
        AdvancedPage {
            id: page

            width: 600
        }
    }

    // The services wait 400 ms before they write.
    Timer {
        interval: 900
        running: true
        repeat: true
        onTriggered: {
            if (root.step > 0)
                console.log("SAID " + Backup.message);
            if (root.step === root.steps.length) {
                console.log("RESULT ok");
                Qt.exit(0);
                return;
            }
            Backup.path = Quickshell.env("TEST_FILE");
            root.find(page, root.labels[root.steps[root.step++]]).press();
        }
    }
}

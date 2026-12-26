import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// Clicks an app of the Plank on one monitor, with the windows hyprctl reports.
ShellRoot {
    Component.onCompleted: {
        Settings.plankKeepMouse = true;
        PlankService.refreshClients();
        Settings.plankEnabled = true;
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            const item = PlankService.dockItems.find(entry => entry.running);
            if (!item)
                return;
            running = false;
            PlankService.activateItem(item, Number(Quickshell.env("TEST_MONITOR")));
            done.start();
        }
    }

    Timer {
        id: done

        interval: 800
        onTriggered: {
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}

import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// Says what the Plank has on each monitor, and clicks an app on one of them, with the windows hyprctl reports.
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
            for (const monitor of [-1, 0, 1])
                console.log("ITEMS " + monitor + " " + PlankService.itemsOn(monitor).filter(entry => !entry.isSeparator).map(entry => entry.key + ":" + entry.windowCount).join(" "));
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

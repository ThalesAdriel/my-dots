import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "root:/modules"
import "root:/services"

// Takes the battery through TEST_STEPS, each one "status percentage charger".
ShellRoot {
    id: root

    property var steps: Quickshell.env("TEST_STEPS").split(",").filter(step => step !== "")

    function next(): void {
        if (root.steps.length === 0) {
            endTimer.start();
            return;
        }
        writer.command = ["sh", "-c", `cd "$0" && echo $1 > BAT0/status && echo $2 > BAT0/capacity && echo $3 > AC/online`, Quickshell.env("TEST_POWER")].concat(root.steps.shift().split(" "));
        writer.running = true;
    }

    Component.onCompleted: {
        Notifications.doNotDisturb = true;
        for (const [app, urgency] of [["Battery", NotificationUrgency.Critical], ["Battery", NotificationUrgency.Normal], ["Mail", NotificationUrgency.Critical]])
            console.log("SILENCE " + app + " " + urgency + " " + Notifications.shouldPopup({
                appName: app,
                urgency: urgency
            }));
        startTimer.start();
    }

    BatteryWarnings {
    }

    Process {
        id: writer

        onExited: {
            Battery.refresh();
            stepTimer.start();
        }
    }

    Timer {
        id: startTimer

        interval: 400
        onTriggered: root.next()
    }

    Timer {
        id: stepTimer

        interval: 250
        onTriggered: root.next()
    }

    // Longer than the wait before it suspends.
    Timer {
        id: endTimer

        interval: 1500
        onTriggered: {
            console.log("READING " + Battery.active);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}

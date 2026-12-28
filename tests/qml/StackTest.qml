import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "root:/config"
import "root:/components"
import "root:/modules"
import "root:/services"

// Sends real notifications and tells how the list and the toasts have them. Each step is a line with the command that sends it, or one of the words below.
ShellRoot {
    id: root

    property int step: 0
    readonly property var steps: (Quickshell.env("TEST_STEPS") || "").split("\n").filter(step => step !== "")

    function tell(what: string): void {
        const names = list => list.map(notification => notification.summary).join(",");
        console.log("STATE " + JSON.stringify({
            stacks: Notifications.stackKeys.map(key => names(Notifications.stacks[key])),
            toasts: Notifications.popups.map(toast => toast.summary + "+" + Notifications.coveredBy(toast)),
            count: Notifications.count,
            ages: Notifications.history.map(notification => Notifications.ageLabel(notification)),
            icons: Notifications.history.map(notification => Notifications.imageSource(notification)),
            actions: Notifications.history.map(notification => notification.actions.length),
            height: front.implicitHeight,
            open: front.open
        }));
    }

    NotificationPopups {
    }

    // The stack with the newest, in no window at all.
    Item {
        NotificationStack {
            id: front

            items: Notifications.stacks[Notifications.stackKeys[0]] || []
            width: 300
            onToggled: front.expanded = !front.expanded
        }
    }

    Process {
        id: sender

        onExited: exitCode => {
            if (exitCode !== 0)
                console.log("RESULT not sent");
        }
    }

    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: {
            if (root.step > 0)
                root.tell(root.steps[root.step - 1]);

            if (root.step === root.steps.length) {
                console.log("RESULT ok");
                Qt.exit(0);
                return;
            }

            const what = root.steps[root.step++];
            if (what === "wait")
                return;
            if (what === "open")
                front.toggled();
            else if (what === "clear")
                front.clear();
            else if (what === "clear all")
                Notifications.dismissAll();
            else if (what === "forget")
                Settings.keepNotifications = false;
            else {
                sender.command = JSON.parse(what);
                sender.running = true;
            }
        }
    }
}

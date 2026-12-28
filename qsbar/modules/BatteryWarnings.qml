import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// Says that the battery is running out, once for each line it goes below, and suspends below the last one.
Scope {
    id: root

    readonly property var lines: [5, 10, 20]

    // The last line it went below, or 0. It wobbles around them, so only the charger or a good margin starts over.
    property int below: 0

    // Asked again before suspending, as the charger may be in by then.
    property bool suspending: false

    readonly property bool draining: Battery.present && !Battery.pluggedIn && !Battery.full

    function clear(): void {
        for (const item of Notifications.tracked.slice()) {
            if (item.appName === "Battery")
                item.dismiss();
        }
    }

    function tell(icon: string, body: string): void {
        root.clear();
        Quickshell.execDetached(["notify-send", "-a", "Battery", "-u", "critical", "-i", icon, "Battery at " + Battery.percent + "%", body]);
    }

    function check(): void {
        if (!root.draining || Battery.percent > 25) {
            if (root.below !== 0)
                root.clear();
            root.below = 0;
            root.suspending = false;
            suspendTimer.stop();
            return;
        }

        if (root.suspending) {
            root.suspending = false;
            Quickshell.execDetached(["sh", (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr/hyprland/scripts/power.sh", "suspend"]);
            return;
        }

        const line = root.lines.find(entry => Battery.percent <= entry) || 0;
        if (line === 0 || (root.below !== 0 && line >= root.below))
            return;
        root.below = line;

        if (line === 5 && Settings.batterySuspend) {
            root.tell("battery-caution", "Suspending in 30 seconds. Plug in the charger to go on.");
            suspendTimer.start();
        } else if (Settings.batteryWarnings) {
            root.tell(line === 20 ? "battery-low" : "battery-caution", Battery.timeLabel !== "" ? "About " + Battery.timeLabel + " left." : "Plug in the charger soon.");
        }
    }

    Connections {
        target: Battery

        function onMeasured(): void {
            root.check();
        }
    }

    Timer {
        id: suspendTimer

        interval: 30000
        onTriggered: {
            root.suspending = true;
            Battery.refresh();
        }
    }
}

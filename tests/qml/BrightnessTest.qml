import QtQuick
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Presses the brightness keys and drags one slider, on the screens the fake brightnessctl and ddcutil have.
ShellRoot {
    id: root

    property int step: -1
    readonly property var steps: (Quickshell.env("TEST_STEPS") || "").split(" ").filter(step => step !== "")

    function tell(what: string): void {
        console.log("STATE " + [what, Brightness.screens.map(screen => screen.label + "=" + screen.level).join(" "), Notifications.popups.map(toast => toast.summary).join("|"), Brightness.problem].join(";"));
    }

    MediaKeys {
        id: keys
    }

    // What the toggle of Settings changes.
    readonly property bool ready: InputConfig.loaded

    // Each one after what the one before asked for has been done.
    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: {
            if (root.step === -1) {
                root.tell("start");
            } else {
                root.tell(root.steps[root.step]);
            }

            root.step++;
            if (root.step >= root.steps.length) {
                console.log("RESULT ok");
                Qt.exit(0);
                return;
            }

            const [what, argument] = root.steps[root.step].split(":");
            if (what === "up")
                keys.dim(1);
            else if (what === "down")
                keys.dim(-1);
            else if (what === "hold")
                for (let n = 0; n < 30; n++)
                    keys.dim(-1);
            else if (what === "drag")
                for (const value of [80, 70, 60, 50, Number(argument)])
                    Brightness.screens[Brightness.screens.length - 1].set(value);
            else if (what === "knob")
                Quickshell.execDetached(["sh", "-c", 'echo "$1" > "$2"', "sh", argument, Quickshell.env("TEST_MONITOR")]);
            else if (what === "swap")
                InputConfig.invertBrightnessKeys = !InputConfig.invertBrightnessKeys;
            else if (what === "open")
                Brightness.watching = true;
        }
    }
}

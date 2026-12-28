pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Everything that can be dimmed: the backlight of a laptop and the monitors that answer over DDC. Where there is neither, the picture itself.
Singleton {
    id: root

    // Set while the control center is open.
    property bool watching: false

    // What the last look found: { id, kind, bus, label, percent, maximum } each. The kind is "backlight", "ddc" or "gamma".
    property var found: []

    // One per screen, with its level and set().
    readonly property var screens: dimmers.instances
    readonly property bool available: root.found.length > 0

    // Why a monitor outside the laptop cannot be dimmed: "missing" without ddcutil, "restart" until the kernel has its module, "silent" when none of them answers.
    property string problem: ""

    readonly property bool external: Quickshell.screens.some(screen => !/^(eDP|LVDS|DSI)/.test(screen.name))

    // Every question in one go. Only looking for monitors is slow, up to a second or two, and a laptop on its own does without it.
    readonly property string probeScript: `command -v hyprctl >/dev/null 2>&1 && echo gamma
brightnessctl -m -c backlight 2>/dev/null
[ "$1" = true ] || exit 0
command -v ddcutil >/dev/null 2>&1 || { echo missing; exit 0; }
set -- /dev/i2c-*
[ -e "$1" ] || { echo restart; exit 0; }
ddcutil detect --terse 2>/dev/null | while IFS= read -r line; do
    case $line in
    "Display "*) answers=yes ;;
    [!\\ ]*) answers= ;;
    *"I2C bus:"*) bus=\${line##*-} ;;
    *"Monitor:"*) [ -z "$answers" ] || echo "ddc $bus $(ddcutil --bus "$bus" --terse getvcp 10 2>/dev/null) \${line#*Monitor:}" ;;
    esac
done
exit 0`

    function look(): void {
        if (probe.running) {
            lookTimer.restart();
            return;
        }
        probe.command = ["sh", "-c", root.probeScript, "qsbar-brightness", String(root.external)];
        probe.running = true;
    }

    function backlightPercent(line: string): int {
        const match = /^[^,]*,[^,]*,[^,]*,(\d+)%/.exec(line);
        return match ? Math.min(Number(match[1]), 100) : -1;
    }

    // Some monitors count to something other than 100.
    function ddcPercent(current: string, maximum: string): int {
        return Math.round(Number(current) / Math.max(Number(maximum), 1) * 100);
    }

    function parse(text: string): void {
        const lines = text.split("\n");
        const next = [];

        for (const line of lines) {
            const percent = root.backlightPercent(line);
            if (percent >= 0)
                next.push({ id: "backlight", kind: "backlight", bus: "", label: "Built-in display", percent: percent, maximum: 100 });

            const monitor = /^ddc (\d+) VCP 10 C (\d+) (\d+)\s+[^:]*:([^:]*)/.exec(line);
            if (monitor)
                next.push({ id: "ddc " + monitor[1], kind: "ddc", bus: monitor[1], label: monitor[4].replace(/\W+$/, "") || "Monitor", percent: root.ddcPercent(monitor[2], monitor[3]), maximum: Number(monitor[3]) });
        }

        root.problem = lines.find(line => line === "missing" || line === "restart") || (root.external && !next.some(item => item.kind === "ddc") ? "silent" : "");

        if (next.length === 0 && lines.indexOf("gamma") !== -1)
            next.push({ id: "gamma", kind: "gamma", bus: "", label: "Picture", percent: 100, maximum: 100 });

        root.found = next;
    }

    // A dark picture from before the light itself could be changed, which nothing else would undo.
    readonly property bool darkened: root.available && root.found[0].kind !== "gamma" && Settings.gammaBrightness !== 100

    onDarkenedChanged: {
        if (!root.darkened)
            return;
        Settings.gammaBrightness = 100;
        Quickshell.execDetached(["hyprctl", "hyprsunset", "gamma", "100"]);
    }

    // The keys move every screen by the same amount, so what is darker stays darker.
    function step(direction: int): void {
        for (const screen of root.screens)
            screen.step(direction);
    }

    component Dimmer: Scope {
        id: dimmer

        required property string modelData
        readonly property var about: root.found.find(item => item.id === dimmer.modelData) || null

        // Held here, so what belongs to a screen that is gone does not turn into null on its way out.
        property string kind: ""
        property string label: ""
        property string bus: ""
        property int maximum: 100
        property int percent: 0

        // A backlight at 1% is still a lit panel you can find the slider on.
        readonly property int minimum: dimmer.kind === "gamma" ? 10 : 1

        // What the slider is holding mid drag.
        property int pending: -1

        // hyprsunset has no getter for the gamma it is applying.
        readonly property int level: dimmer.pending >= 0 ? dimmer.pending : dimmer.kind === "gamma" ? Settings.gammaBrightness : dimmer.percent

        onAboutChanged: dimmer.learn()
        Component.onCompleted: dimmer.learn()

        function learn(): void {
            if (dimmer.about === null)
                return;
            dimmer.kind = dimmer.about.kind;
            dimmer.label = dimmer.about.label;
            dimmer.bus = dimmer.about.bus;
            dimmer.maximum = dimmer.about.maximum;
            dimmer.percent = dimmer.about.percent;
        }

        function set(value: real): void {
            const clamped = Math.min(Math.max(Math.round(value), dimmer.minimum), 100);
            if (clamped === dimmer.level)
                return;

            dimmer.pending = clamped;
            applyTimer.restart();
        }

        // Up from the bottom goes to 10 and not to 11.
        function step(direction: int): void {
            dimmer.set(direction > 0 && dimmer.level < 10 ? 10 : dimmer.level + direction * 10);
        }

        function refresh(): void {
            if (dimmer.kind === "gamma" || readProcess.running)
                return;
            readProcess.command = dimmer.kind === "ddc" ? ["ddcutil", "--bus", dimmer.bus, "--skip-ddc-checks", "--terse", "getvcp", "10"] : ["brightnessctl", "-m", "-c", "backlight"];
            readProcess.running = true;
        }

        Process {
            id: readProcess

            stdout: StdioCollector {
                onStreamFinished: {
                    const monitor = /VCP 10 C (\d+) (\d+)/.exec(this.text);
                    const value = monitor ? root.ddcPercent(monitor[1], monitor[2]) : root.backlightPercent(this.text);
                    if (value >= 0)
                        dimmer.percent = value;

                    // Only once nothing is still on its way, or the slider would snap back under a pointer that is still dragging it.
                    if (!applyTimer.running && !setProcess.running)
                        dimmer.pending = -1;
                }
            }
        }

        Process {
            id: setProcess

            property int value: 0

            onExited: exitCode => {
                // A backlight says what it landed on, and rounding means that is not always what it was asked for.
                if (dimmer.kind === "backlight" || exitCode !== 0) {
                    dimmer.refresh();
                    return;
                }

                dimmer.percent = setProcess.value;
                if (!applyTimer.running)
                    dimmer.pending = -1;
            }
        }

        // Short enough to feel like the slider drives the screen directly, long enough that a drag is a handful of writes rather than one per frame.
        // A monitor takes longer than this for each, even without the checks, and only gets the last value of the meantime.
        Timer {
            id: applyTimer

            interval: 60

            onTriggered: {
                if (setProcess.running) {
                    applyTimer.restart();
                    return;
                }

                const value = dimmer.pending;
                setProcess.value = value;
                if (dimmer.kind === "gamma") {
                    // Remembered as it is applied rather than after, or a reload shows one number while the screen is at another.
                    Settings.gammaBrightness = value;
                    setProcess.command = ["hyprctl", "hyprsunset", "gamma", String(value)];
                } else if (dimmer.kind === "ddc") {
                    setProcess.command = ["ddcutil", "--bus", dimmer.bus, "--skip-ddc-checks", "--noverify", "setvcp", "10", String(Math.round(value * dimmer.maximum / 100))];
                } else {
                    setProcess.command = ["brightnessctl", "-m", "-c", "backlight", "set", value + "%"];
                }

                setProcess.running = true;
            }
        }

        // Only the backlight, which other things also move and is quick to read.
        Timer {
            interval: 2000
            running: root.watching && dimmer.kind === "backlight" && dimmer.pending < 0
            repeat: true
            onTriggered: dimmer.refresh()
        }

        // hyprsunset comes up on its profile's gamma and starts from the same hyprland.start block.
        Timer {
            interval: 3000
            running: dimmer.kind === "gamma" && Settings.gammaBrightness !== 100
            repeat: false

            onTriggered: Quickshell.execDetached(["hyprctl", "hyprsunset", "gamma", String(Settings.gammaBrightness)])
        }
    }

    // By name, so a monitor that was already there keeps its slider when another one arrives.
    Variants {
        id: dimmers

        model: root.found.map(item => item.id)

        Dimmer {
        }
    }

    Process {
        id: probe

        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }

    // A monitor that was just plugged in needs a moment before it answers.
    Timer {
        id: lookTimer

        interval: 2000
        onTriggered: root.look()
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            lookTimer.restart();
        }
    }

    // The monitors have buttons of their own.
    onWatchingChanged: {
        if (!root.watching)
            return;
        for (const screen of root.screens)
            screen.refresh();
    }

    // One look at startup rather than on first open.
    Component.onCompleted: root.look()
}

pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Everything that can be dimmed: the backlight of a laptop, the monitors that answer over DDC and, for a screen that has neither, its picture.
Singleton {
    id: root

    // Set while the control center is open.
    property bool watching: false

    // What the last look found: { id, kind, bus, label, percent, maximum } each. The kind is "backlight", "ddc" or "picture".
    property var found: []

    // One per screen, with its level and set().
    readonly property var screens: dimmers.instances
    readonly property bool available: root.found.length > 0

    // Why the light of a monitor outside the laptop cannot be changed: "missing" without ddcutil, "restart" until the kernel has its module,
    // "picture" when it does not answer and "silent" when its picture cannot be darkened either.
    property string problem: ""

    readonly property bool external: Quickshell.screens.some(screen => root.isExternal(screen))

    function isExternal(screen: var): bool {
        return !/^(eDP|LVDS|DSI)/.test(screen.name);
    }

    // The names of the screens whose picture can be darkened, as far as they were asked.
    property var possible: []

    // What has to be darker than it is, as in "HDMI-A-1=70 DP-2=40".
    readonly property string darkness: Quickshell.screens.map(screen => [screen.name, root.picture(screen)]).filter(([, percent]) => percent < 100).map(pair => pair.join("=")).join(" ")

    function pictureKey(screen: var): string {
        return screen.name + " " + screen.model;
    }

    function picture(screen: var): int {
        return Settings.darkenedScreens[root.pictureKey(screen)] ?? 100;
    }

    // Every question in one go. Only looking for monitors is slow, up to a second or two, and a laptop on its own does without it.
    readonly property string probeScript: `light=$(brightnessctl -m -c backlight 2>/dev/null) && echo "$light"
if [ "$1" = true ] || [ -z "$light" ]; then
    [ -z "$2" ] || python3 "$2" --list 2>/dev/null | sed "s/^/picture /"
fi
[ "$1" = true ] || exit 0
command -v ddcutil >/dev/null 2>&1 || { echo missing; exit 0; }
set -- /dev/i2c-*
[ -e "$1" ] || { echo restart; exit 0; }
ddcutil detect --terse 2>/dev/null | while IFS= read -r line; do
    case $line in
    "Display "*) answers=yes name=none ;;
    [!\\ ]*) answers= ;;
    *"I2C bus:"*) bus=\${line##*-} ;;
    *DRM?connector:*) name=\${line##*card} ;;
    *"Monitor:"*) [ -z "$answers" ] || echo "ddc $bus \${name#*-} $(ddcutil --bus "$bus" --terse getvcp 10 2>/dev/null) \${line#*Monitor:}" ;;
    esac
done
exit 0`

    function look(): void {
        if (probe.running) {
            lookTimer.restart();
            return;
        }
        // The one that is darkening a screen already says what it can do.
        probe.command = ["sh", "-c", root.probeScript, "qsbar-brightness", String(root.external), root.darkness !== "" ? "" : darkener.program];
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
        const connected = [];

        for (const line of lines) {
            const percent = root.backlightPercent(line);
            if (percent >= 0)
                next.push({ id: "backlight", kind: "backlight", bus: "", label: "Built-in display", percent: percent, maximum: 100 });

            const monitor = /^ddc (\d+) (\S+) VCP 10 C (\d+) (\d+)\s+[^:]*:([^:]*)/.exec(line);
            if (monitor) {
                next.push({ id: "ddc " + monitor[1], kind: "ddc", bus: monitor[1], label: monitor[5].replace(/\W+$/, "") || "Monitor", percent: root.ddcPercent(monitor[3], monitor[4]), maximum: Number(monitor[4]) });
                connected.push(monitor[2]);
            }

            if (line.startsWith("picture "))
                root.allow(line.slice(8));
        }

        const lit = next.length > 0 && next[0].kind === "backlight";
        const dark = Quickshell.screens.filter(screen => root.isExternal(screen) ? !connected.includes(screen.name) : !lit);
        const pictures = dark.filter(screen => root.possible.includes(screen.name));
        for (const screen of pictures) {
            const key = root.pictureKey(screen);
            next.push({ id: "picture " + key, kind: "picture", bus: key, label: screen.model.replace(/\W+$/, "") || screen.name, percent: 100, maximum: 100 });
        }

        root.problem = lines.find(line => line === "missing" || line === "restart") || (!dark.some(root.isExternal) ? "" : dark.length > pictures.length ? "silent" : "picture");

        root.found = next;
        root.brighten(Quickshell.screens.filter(screen => !dark.includes(screen)));
    }

    function allow(name: string): void {
        if (!root.possible.includes(name))
            root.possible = root.possible.concat(name);
    }

    // A dark picture from before the light itself could be changed, which nothing else would undo.
    function brighten(screens: var): void {
        const saved = Object.assign({}, Settings.darkenedScreens);
        const old = screens.map(root.pictureKey).filter(key => key in saved);
        for (const key of old)
            delete saved[key];
        if (old.length > 0)
            Settings.darkenedScreens = saved;
    }

    // From when all the screens were darkened at once. hyprsunset would stay at it until the next login.
    readonly property bool darkened: Settings.loaded && Settings.gammaBrightness !== 100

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
        readonly property int minimum: dimmer.kind === "picture" ? 10 : 1

        // What the slider is holding mid drag.
        property int pending: -1

        readonly property int level: dimmer.pending >= 0 ? dimmer.pending : dimmer.kind === "picture" ? Settings.darkenedScreens[dimmer.bus] ?? 100 : dimmer.percent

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
            if (dimmer.kind === "picture" || readProcess.running)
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
                if (dimmer.kind === "picture") {
                    // The darkener follows what is saved.
                    Settings.darkenedScreens = Object.assign({}, Settings.darkenedScreens, { [dimmer.bus]: value });
                    dimmer.pending = -1;
                    return;
                }

                setProcess.value = value;
                if (dimmer.kind === "ddc") {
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

    // Only there while a picture is darker than it could be, and gone with the bar.
    Process {
        id: darkener

        readonly property string program: Quickshell.shellPath("tools/darken.py")

        function tell(): void {
            darkener.write(root.darkness + "\n");
        }

        running: root.darkness !== ""
        command: ["python3", darkener.program]
        stdinEnabled: true
        onStarted: darkener.tell()

        stdout: SplitParser {
            onRead: name => {
                if (root.possible.includes(name))
                    return;
                root.allow(name);
                if (!probe.running)
                    lookTimer.restart();
            }
        }
    }

    onDarknessChanged: {
        if (darkener.running)
            darkener.tell();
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

    // One look at startup rather than on first open, once it is known what is being darkened.
    readonly property bool ready: Settings.loaded

    onReadyChanged: root.look()
}

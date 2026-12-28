pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// quickgreet's settings file, edited from here.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || "/home"
    readonly property string dir: Quickshell.env("QUICKGREET_DIR") || "/var/lib/quickgreet"

    // All of it, for Backup.
    readonly property var stored: adapter

    property alias background: adapter.background
    property alias color: adapter.color
    readonly property string wallpaper: adapter.wallpaper
    readonly property string avatar: adapter.avatar

    // The copies the greeter shows, new ones after every pick.
    readonly property string wallpaperCopied: adapter.wallpaper !== "" ? "file://" + root.dir + "/wallpaper?" + adapter.stamp : ""
    readonly property string avatarCopied: adapter.avatar !== "" ? "file://" + root.dir + "/avatar?" + adapter.stamp : ""
    property alias dim: adapter.dim
    property alias blur: adapter.blur
    property alias theme: adapter.theme
    property alias animation: adapter.animation
    property alias animationOpacity: adapter.animationOpacity
    property alias animationSpeed: adapter.animationSpeed
    property alias border: adapter.border
    property alias rounding: adapter.rounding
    property alias uiScale: adapter.scale
    property alias showClock: adapter.showClock
    property alias clockUse12Hour: adapter.clockUse12Hour
    property alias clockShowSeconds: adapter.clockShowSeconds
    property alias clockSize: adapter.clockSize
    property alias cardPosition: adapter.cardPosition
    property alias cardX: adapter.cardX
    property alias cardY: adapter.cardY
    property alias clockX: adapter.clockX
    property alias clockY: adapter.clockY
    property alias cornerX: adapter.cornerX
    property alias cornerY: adapter.cornerY
    property alias batteryX: adapter.batteryX
    property alias batteryY: adapter.batteryY
    property alias cardOpacity: adapter.cardOpacity
    property alias showPowerButtons: adapter.showPowerButtons
    property alias showSessionMenu: adapter.showSessionMenu
    property alias showAvatar: adapter.showAvatar
    property alias showBattery: adapter.showBattery
    property alias followPointer: adapter.followPointer

    // Not installed yet: there is no file, and nowhere to write one.
    property bool missing: false

    // The file is there but did not parse.
    property bool broken: false

    property string lastError: ""

    readonly property var themes: ["system", "dracula", "catppuccin", "nord", "tokyo-night", "gruvbox", "solarized", "monochrome"]

    // The colours of those themes, as quickgreet/config/Config.qml has them, for the preview to draw with.
    readonly property var palettes: ({
            dracula: {
                bg: "#282a36",
                active: "#44475a",
                primary: "#bd93f9",
                secondary: "#8be9fd",
                accent: "#50fa7b",
                fg: "#f8f8f2",
                muted: "#6272a4"
            },
            catppuccin: {
                bg: "#1e1e2e",
                active: "#313244",
                primary: "#cba6f7",
                secondary: "#89b4fa",
                accent: "#a6e3a1",
                fg: "#cdd6f4",
                muted: "#a6adc8"
            },
            nord: {
                bg: "#2e3440",
                active: "#3b4252",
                primary: "#81a1c1",
                secondary: "#88c0d0",
                accent: "#8fbcbb",
                fg: "#eceff4",
                muted: "#d8dee9"
            },
            "tokyo-night": {
                bg: "#1a1b26",
                active: "#24283b",
                primary: "#7aa2f7",
                secondary: "#bb9af7",
                accent: "#9ece6a",
                fg: "#c0caf5",
                muted: "#565f89"
            },
            gruvbox: {
                bg: "#282828",
                active: "#3c3836",
                primary: "#fe8019",
                secondary: "#8ec07c",
                accent: "#fabd2f",
                fg: "#ebdbb2",
                muted: "#bdae93"
            },
            solarized: {
                bg: "#002b36",
                active: "#073642",
                primary: "#268bd2",
                secondary: "#2aa198",
                accent: "#859900",
                fg: "#fdf6e3",
                muted: "#93a1a1"
            },
            monochrome: {
                bg: "#1a1a1a",
                active: "#2a2a2a",
                primary: "#ffffff",
                secondary: "#cccccc",
                accent: "#888888",
                fg: "#ffffff",
                muted: "#666666"
            }
        })
    readonly property var palette: root.palettes[adapter.theme] || ({
            bg: Settings.surfaceColor,
            active: Qt.tint(Settings.surfaceColor, Qt.rgba(1, 1, 1, 0.08)),
            primary: Settings.accentColor,
            secondary: root.mix(Settings.accentColor, "#ffffff", 0.35),
            accent: Settings.accentColor,
            fg: "#ffffff",
            muted: "#8c8c8c"
        })

    // Dimmest to brightest, what the animations are drawn in.
    readonly property var ramp: {
        const p = root.palette;
        return [root.mix(p.bg, p.secondary, 0.45), p.secondary, root.mix(p.secondary, p.primary, 0.5), p.primary, p.accent, p.fg];
    }

    readonly property var animations: ["none", "matrix", "rain", "fireworks", "aquarium", "spiral"]

    // From nothing at all, through the two bars of the mockup, to a whole frame and the plainer characters it can be drawn in.
    readonly property var borders: ["none", "brackets", "corners", "dashed", "rounded", "double", "ascii"]

    readonly property var labels: ({
            "system": "System (accent colour)",
            "tokyo-night": "Tokyo Night",
            "ascii": "ASCII"
        })

    function mix(from: color, to: color, amount: real): color {
        return Qt.rgba(from.r + (to.r - from.r) * amount, from.g + (to.g - from.g) * amount, from.b + (to.b - from.b) * amount, 1);
    }

    // What the pickers show for a value: its own label, or the name with its first letter up.
    function label(value: string): string {
        return root.labels[value] || value.charAt(0).toUpperCase() + value.slice(1);
    }

    // The system theme is drawn in qsbar's surface and accent colours.
    function syncColours(): void {
        if (root.missing || root.broken)
            return;
        if (adapter.accent !== Settings.accentColor)
            adapter.accent = Settings.accentColor;
        if (adapter.surface !== Settings.surfaceColor)
            adapter.surface = Settings.surfaceColor;
    }

    Connections {
        target: Settings

        function onAccentColorChanged(): void {
            root.syncColours();
        }

        function onSurfaceColorChanged(): void {
            root.syncColours();
        }
    }

    // The same rules quicklock's settings follow.
    function expand(value: string): string {
        if (!value)
            return "";
        const path = value.startsWith("file://") ? value.slice(7) : value;
        const full = path.startsWith("~/") ? root.home + path.slice(1) : path;
        return full.startsWith("/") ? full : "";
    }

    // A picture for the greeter.
    function setPicture(kind: string, path: string): void {
        root.lastError = "";
        const copier = kind === "avatar" ? avatarCopy : wallpaperCopy;
        if (path.trim() === "") {
            copier.start("", kind, "");
            return;
        }
        const source = root.expand(path.trim());
        if (source === "") {
            root.lastError = "Not a path: " + path;
            return;
        }
        copier.start(source, kind, path.trim());
    }

    // The greeter as it will look, over everything, until Esc or a power button.
    function test(): void {
        root.lastError = "";
        UiState.settingsOpen = false;
        tester.running = false;
        tester.running = true;
    }

    // The card and the clock on one side of the screen, wherever they had been dragged to.
    readonly property bool arranged: adapter.cardX < 0 && adapter.cardY < 0 && adapter.clockX < 0 && adapter.clockY < 0

    function arrange(side: string): void {
        adapter.cardPosition = side;
        adapter.cardX = -1;
        adapter.cardY = -1;
        adapter.clockX = -1;
        adapter.clockY = -1;
    }

    function restorePlaces(): void {
        root.arrange(adapter.cardPosition);
        adapter.cornerX = -1;
        adapter.cornerY = -1;
        adapter.batteryX = -1;
        adapter.batteryY = -1;
    }

    function restoreDefaults(): void {
        root.lastError = "";
        adapter.background = "image";
        adapter.color = "#1b1b1b";
        adapter.dim = 0.34;
        adapter.blur = 56;
        adapter.theme = "system";
        adapter.animation = "none";
        adapter.animationOpacity = 0.5;
        adapter.animationSpeed = 100;
        adapter.border = "brackets";
        adapter.rounding = 0;
        adapter.scale = 1;
        adapter.showClock = true;
        adapter.clockUse12Hour = false;
        adapter.clockShowSeconds = false;
        adapter.clockSize = 64;
        adapter.cardPosition = "center";
        root.restorePlaces();
        adapter.cardOpacity = 0.62;
        adapter.showPowerButtons = true;
        adapter.showSessionMenu = true;
        adapter.showAvatar = true;
        adapter.showBattery = true;
        adapter.followPointer = true;
        root.setPicture("wallpaper", "");
        root.setPicture("avatar", "");
    }

    // One per picture, so picking the wallpaper and then the avatar in quick succession does not cut the first copy short.
    component Copier: Process {
        id: copier

        property string kind: ""
        property string path: ""

        function start(source: string, kind: string, path: string): void {
            copier.running = false;
            copier.kind = kind;
            copier.path = path;
            const target = root.dir + "/" + kind;
            copier.command = source === "" ? ["rm", "-f", "--", target] : ["sh", "-c", "cp -f -- \"$1\" \"$2.tmp\" && chmod 644 \"$2.tmp\" && mv -f -- \"$2.tmp\" \"$2\"", "qsbar-greet", source, target];
            copier.running = true;
        }

        stderr: StdioCollector {
            id: copyErrors
        }

        onExited: exitCode => {
            if (exitCode !== 0) {
                root.lastError = copyErrors.text.trim().split("\n")[0] || "Could not copy the picture into " + root.dir;
                return;
            }
            adapter[copier.kind] = copier.path;
            adapter.stamp = Date.now();
        }
    }

    Copier {
        id: wallpaperCopy
    }

    Copier {
        id: avatarCopy
    }

    Process {
        id: tester

        // Prefer the user's config copy when testing so local edits show up immediately; fall back to system install.
        command: ["sh", "-c", "for q in \"${XDG_CONFIG_HOME:-$HOME/.config}/quickgreet/quickgreet\" /usr/share/quickgreet/quickgreet; do [ -x \"$q\" ] && exec \"$q\"; done; exit 127"]

        onExited: exitCode => {
            if (exitCode === 127)
                root.lastError = "quickgreet is not installed: run ./install.sh config from the dotfiles";
        }
    }

    FileView {
        id: file

        path: root.dir + "/quickgreet.json"
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: {
            root.broken = false;
            root.missing = false;
            root.syncColours();
        }
        onLoadFailed: error => {
            root.missing = error === FileViewError.FileNotFound;
            root.broken = !root.missing;
        }

        // Debounced like Settings: a slider hands over a value per mouse move.
        onAdapterUpdated: writeTimer.restart()

        JsonAdapter {
            id: adapter

            property string background: "image"
            property string color: "#1b1b1b"
            property string wallpaper: ""
            property string avatar: ""
            property real stamp: 0
            property real dim: 0.34
            property int blur: 56
            property string theme: "system"
            property string accent: "#e01b24"
            property string surface: "#000000"
            property string animation: "none"
            property real animationOpacity: 0.5
            property int animationSpeed: 100
            property string border: "brackets"
            property int rounding: 0
            property real scale: 1
            property bool showClock: true
            property bool clockUse12Hour: false
            property bool clockShowSeconds: false
            property int clockSize: 64
            property string cardPosition: "center"
            property real cardX: -1
            property real cardY: -1
            property real clockX: -1
            property real clockY: -1
            property real cornerX: -1
            property real cornerY: -1
            property real batteryX: -1
            property real batteryY: -1
            property real cardOpacity: 0.62
            property bool showPowerButtons: true
            property bool showSessionMenu: true
            property bool showAvatar: true
            property bool showBattery: true
            property bool followPointer: true
        }
    }

    Timer {
        id: writeTimer

        interval: 400
        onTriggered: {
            if (!root.broken && !root.missing)
                file.writeAdapter();
        }
    }
}

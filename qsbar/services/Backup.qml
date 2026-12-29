pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Everything picked in Settings in one file, to take to another computer or to go back to.
Singleton {
    id: root

    property string path: "~/my-dots-settings.json"
    readonly property string fullPath: Paths.expand(root.path)

    property string message: ""
    property bool failed: false

    // What there was before the last import, until the bar closes.
    property var before: null

    // The monitors of this computer, and what was done when.
    readonly property var onlyHere: ["barMonitor", "plankMonitor", "displayLayout", "darkenedScreens", "gammaBrightness", "nightLightDecidedAt", "updateCheckedAt", "wallpaperChangedAt"]

    // A lock screen that asks a service of another computer may never open again.
    readonly property var notOfTheLock: ["pam"]

    // The login screen shows copies of its pictures, and the bar gives it its colours.
    readonly property var notOfTheGreeter: ["wallpaper", "avatar", "stamp", "accent", "surface"]

    readonly property var themeKeys: Object.keys(SystemTheme.interfaceKeys).concat(["cursor_theme", "cursor_size", "title_buttons", "accent_from_bar", "flatpak_theme"])

    // The keys of a JsonAdapter are its properties. A copy, as what it hands over changes with it and its lists are not quite arrays.
    function read(adapter: var, without: var): var {
        const values = {};
        for (const key in adapter) {
            if (key !== "objectName" && typeof adapter[key] !== "function" && without.indexOf(key) === -1)
                values[key] = adapter[key];
        }
        return JSON.parse(JSON.stringify(values));
    }

    // Only what is there already and is still the same kind of thing. The file may come from another version, or from an editor.
    function adopt(adapter: var, values: var, without: var): void {
        if (!root.isObject(values))
            return;
        const current = root.read(adapter, without);
        for (const key of Object.keys(current)) {
            const value = values[key];
            if (value !== undefined && value !== null && typeof value === typeof current[key] && Array.isArray(value) === Array.isArray(current[key]))
                adapter[key] = value;
        }
    }

    function isObject(value: var): bool {
        return typeof value === "object" && value !== null && !Array.isArray(value);
    }

    function collect(): var {
        return {
            "my-dots": 1,
            date: new Date().toISOString(),
            settings: root.read(Settings.stored, root.onlyHere),
            input: InputConfig.currentState(),
            theme: SystemTheme.values,
            startup: StartupApps.entries,
            lock: root.read(LockConfig.stored, root.notOfTheLock),
            greeter: root.read(GreetConfig.stored, root.notOfTheGreeter),
            keybinds: userFile.text()
        };
    }

    function apply(backup: var): void {
        root.adopt(Settings.stored, backup.settings, root.onlyHere);
        root.adopt(LockConfig.stored, backup.lock, root.notOfTheLock);
        root.adopt(GreetConfig.stored, backup.greeter, root.notOfTheGreeter);

        if (root.isObject(backup.input)) {
            InputConfig.applyState(backup.input);
            InputConfig.persistAndApply();
        }

        // The light or dark style first, as it also picks a GTK theme.
        if (root.isObject(backup.theme)) {
            for (const key of root.themeKeys.slice().sort((a, b) => (b === "color_scheme") - (a === "color_scheme"))) {
                const value = backup.theme[key];
                if ((typeof value === "string" || typeof value === "number") && value !== SystemTheme.values[key])
                    SystemTheme.set(key, value);
            }
        }

        if (Array.isArray(backup.startup))
            StartupApps.adopt(backup.startup);
        if (typeof backup.keybinds === "string" && backup.keybinds !== userFile.text())
            userFile.setText(backup.keybinds);
    }

    function say(message: string, failed: bool): void {
        root.message = message;
        root.failed = failed;
    }

    function save(): void {
        if (!root.fullPath.startsWith("/") || root.fullPath.endsWith("/"))
            return root.say("That is not the path of a file.", true);
        if (!root.path.trim().endsWith(".json"))
            root.path = root.path.trim() + ".json";
        file.setText(JSON.stringify(root.collect(), null, 2) + "\n");
    }

    // Not read before it is asked for.
    function load(): void {
        file.reload();
        file.text();
    }

    function take(text: string): void {
        let backup = null;
        try {
            backup = JSON.parse(text);
        } catch (error) {
            // The same as any other file.
        }
        if (!root.isObject(backup) || backup["my-dots"] === undefined)
            return root.say("That file was not made by the export here.", true);
        if (backup["my-dots"] !== 1)
            return root.say("That file is from a newer version. Update first.", true);

        // Exported somewhere without one, which is no reason to lose the one here.
        if (backup.keybinds === "")
            delete backup.keybinds;

        root.before = root.collect();
        root.apply(backup);
        const date = new Date(backup.date);
        root.say("Imported" + (isNaN(date) ? "" : " what was saved on " + Qt.formatDate(date, "d MMMM yyyy")) + ".", false);
    }

    function undo(): void {
        if (root.before === null)
            return;
        root.apply(root.before);
        root.before = null;
        root.say("The settings from before the import are back.", false);
    }

    FileView {
        id: file

        path: root.fullPath
        preload: false
        printErrors: false

        onSaved: root.say("Saved to " + root.path + ".", false)
        onSaveFailed: root.say("Could not write to " + root.path + ".", true)
        onLoaded: root.take(file.text())
        onLoadFailed: root.say("Could not read " + root.path + ".", true)
    }

    FileView {
        id: userFile

        path: (Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config") + "/hypr/hyprland/user.lua"
        blockLoading: true
        watchChanges: true
        printErrors: false

        // Usually a symlink into a dotfiles checkout, like the others there.
        atomicWrites: false

        onFileChanged: userFile.reload()
    }

    // Each service reads its file when it is first asked for something.
    Component.onCompleted: root.collect()
}
